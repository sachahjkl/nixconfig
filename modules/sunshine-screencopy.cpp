/**
 * @file src/platform/linux/wlgrab.cpp
 * @brief Capture the configured Wayland output through shared memory.
 */
#include <algorithm>
#include <cerrno>
#include <cstring>
#include <limits>
#include <map>
#include <poll.h>
#include <sys/mman.h>
#include <wayland-client.h>

extern "C" {
#include <wlr-screencopy-unstable-v1.h>
#include <xdg-output-unstable-v1.h>
}

#include "cuda.h"
#include "misc.h"
#include "src/platform/common.h"
#include "src/video.h"
#include "vaapi.h"

namespace {
  constexpr auto wayland_timeout = 1000ms;
  constexpr int pixel_size = 4;
  using clock_t = std::chrono::steady_clock;
  using status_t = platf::capture_e;

  template<auto destroy>
  struct wayland_deleter {
    template<class T>
    void operator()(T *proxy) const {
      destroy(proxy);
    }
  };

  template<class T, auto destroy>
  using wayland_ptr = std::unique_ptr<T, wayland_deleter<destroy>>;

  struct geometry_t {
    int x {};
    int y {};
    int width {};
    int height {};

    bool operator==(const geometry_t &) const = default;
  };

  struct monitor_t {
    wayland_ptr<wl_output, wl_output_release> output;
    wayland_ptr<zxdg_output_v1, zxdg_output_v1_destroy> xdg_output;
    geometry_t logical;
    std::string name;
    int width {};
    int height {};
    int transform {WL_OUTPUT_TRANSFORM_NORMAL};

    static constexpr wl_output_listener listener {
      .geometry = [](void *data, wl_output *, int32_t, int32_t, int32_t, int32_t, int32_t, const char *, const char *, int32_t transform) {
        static_cast<monitor_t *>(data)->transform = transform;
      },
      .mode = [](void *data, wl_output *, uint32_t flags, int32_t width, int32_t height, int32_t) {
        auto &monitor = *static_cast<monitor_t *>(data);
        if (flags & WL_OUTPUT_MODE_CURRENT) {
          monitor.width = width;
          monitor.height = height;
        }
      },
      .done = [](void *, wl_output *) {},
      .scale = [](void *, wl_output *, int32_t) {},
      .name = [](void *data, wl_output *, const char *name) {
        static_cast<monitor_t *>(data)->name = name;
      },
      .description = [](void *, wl_output *, const char *) {},
    };

    static constexpr zxdg_output_v1_listener xdg_listener {
      .logical_position = [](void *data, zxdg_output_v1 *, int32_t x, int32_t y) {
        auto &logical = static_cast<monitor_t *>(data)->logical;
        logical.x = x;
        logical.y = y;
      },
      .logical_size = [](void *data, zxdg_output_v1 *, int32_t width, int32_t height) {
        auto &logical = static_cast<monitor_t *>(data)->logical;
        logical.width = width;
        logical.height = height;
      },
      .done = [](void *, zxdg_output_v1 *) {},
      .name = [](void *, zxdg_output_v1 *, const char *) {},
      .description = [](void *, zxdg_output_v1 *, const char *) {},
    };

    void observe(zxdg_output_manager_v1 *manager) {
      xdg_output.reset(zxdg_output_manager_v1_get_xdg_output(manager, output.get()));
      if (xdg_output) {
        zxdg_output_v1_add_listener(xdg_output.get(), &xdg_listener, this);
      }
    }
  };

  class connection_t {
  public:
    bool open(bool track_outputs) {
      display.reset(wl_display_connect(nullptr));
      if (!display) {
        return false;
      }
      registry.reset(wl_display_get_registry(display.get()));
      if (!registry) {
        return false;
      }
      observe_outputs = track_outputs;
      wl_registry_add_listener(registry.get(), &listener, this);

      const auto deadline = clock_t::now() + wayland_timeout;
      return sync(deadline) && shm && screencopy && output_manager &&
             (!track_outputs || sync(deadline));
    }

    template<class Done>
    status_t wait(clock_t::time_point deadline, Done done) {
      for (;;) {
        if (wl_display_dispatch_pending(display.get()) < 0) {
          return status_t::error;
        }
        if (done()) {
          return status_t::ok;
        }
        const auto remaining = deadline - clock_t::now();
        if (remaining <= clock_t::duration::zero()) {
          return status_t::timeout;
        }
        if (wl_display_prepare_read(display.get()) != 0) {
          continue;
        }

        pollfd fd {wl_display_get_fd(display.get()), POLLIN, 0};
        if (wl_display_flush(display.get()) < 0) {
          if (errno != EAGAIN && errno != EINTR) {
            wl_display_cancel_read(display.get());
            return status_t::error;
          }
          fd.events |= POLLOUT;
        }
        const auto result = poll(&fd, 1, std::chrono::ceil<std::chrono::milliseconds>(remaining).count());
        if (result > 0 && (fd.revents & POLLIN)) {
          if (wl_display_read_events(display.get()) < 0) {
            return status_t::error;
          }
          continue;
        }

        wl_display_cancel_read(display.get());
        if ((result < 0 && errno != EINTR) || (fd.revents & (POLLERR | POLLHUP | POLLNVAL))) {
          return status_t::error;
        }
      }
    }

    wayland_ptr<wl_display, wl_display_disconnect> display;
    wayland_ptr<wl_shm, wl_shm_destroy> shm;
    wayland_ptr<zwlr_screencopy_manager_v1, zwlr_screencopy_manager_v1_destroy> screencopy;
    std::map<uint32_t, monitor_t> monitors;

  private:
    bool sync(clock_t::time_point deadline) {
      wayland_ptr<wl_callback, wl_callback_destroy> callback {wl_display_sync(display.get())};
      if (!callback) {
        return false;
      }
      static constexpr wl_callback_listener sync_listener {
        .done = [](void *data, wl_callback *, uint32_t) { *static_cast<bool *>(data) = true; },
      };
      bool done = false;
      wl_callback_add_listener(callback.get(), &sync_listener, &done);
      return wait(deadline, [&] { return done; }) == status_t::ok;
    }

    void global(wl_registry *registry, uint32_t id, const char *interface, uint32_t version) {
      if (std::strcmp(interface, wl_shm_interface.name) == 0 && !shm) {
        shm.reset(static_cast<wl_shm *>(wl_registry_bind(registry, id, &wl_shm_interface, 1)));
      } else if (std::strcmp(interface, zwlr_screencopy_manager_v1_interface.name) == 0 && version >= 3 && !screencopy) {
        screencopy.reset(static_cast<zwlr_screencopy_manager_v1 *>(wl_registry_bind(registry, id, &zwlr_screencopy_manager_v1_interface, 3)));
      } else if (std::strcmp(interface, zxdg_output_manager_v1_interface.name) == 0 && !output_manager) {
        output_manager.reset(static_cast<zxdg_output_manager_v1 *>(wl_registry_bind(registry, id, &zxdg_output_manager_v1_interface, 1)));
        if (output_manager) {
          for (auto &entry : monitors) {
            entry.second.observe(output_manager.get());
          }
        }
      } else if (observe_outputs && std::strcmp(interface, wl_output_interface.name) == 0 && version >= WL_OUTPUT_NAME_SINCE_VERSION) {
        auto output = static_cast<wl_output *>(wl_registry_bind(registry, id, &wl_output_interface, WL_OUTPUT_NAME_SINCE_VERSION));
        if (output) {
          auto &monitor = monitors[id];
          monitor.output.reset(output);
          wl_output_add_listener(output, &monitor_t::listener, &monitor);
          if (output_manager) {
            monitor.observe(output_manager.get());
          }
        }
      }
    }

    static constexpr wl_registry_listener listener {
      .global = [](void *data, wl_registry *registry, uint32_t id, const char *interface, uint32_t version) {
        static_cast<connection_t *>(data)->global(registry, id, interface, version);
      },
      .global_remove = [](void *data, wl_registry *, uint32_t id) {
        static_cast<connection_t *>(data)->monitors.erase(id);
      },
    };

    wayland_ptr<wl_registry, wl_registry_destroy> registry;
    wayland_ptr<zxdg_output_manager_v1, zxdg_output_manager_v1_destroy> output_manager;
    bool observe_outputs {};
  };

  struct buffer_info_t {
    uint32_t format {};
    uint32_t width {};
    uint32_t height {};
    uint32_t stride {};

    bool operator==(const buffer_info_t &) const = default;

    bool is_bgr() const {
      return format == WL_SHM_FORMAT_XRGB8888 || format == WL_SHM_FORMAT_ARGB8888;
    }

    bool is_rgb() const {
      return format == WL_SHM_FORMAT_XBGR8888 || format == WL_SHM_FORMAT_ABGR8888;
    }
  };

  struct shm_buffer_t {
    ~shm_buffer_t() {
      if (bytes != MAP_FAILED) {
        munmap(bytes, size);
      }
    }

    bool init(wl_shm *shm, const buffer_info_t &params) {
      info = params;
      const auto required = static_cast<uint64_t>(info.stride) * info.height;
      if (!required || required > std::numeric_limits<int32_t>::max() ||
          info.stride < static_cast<uint64_t>(info.width) * pixel_size) {
        return false;
      }
      size = required;
      file_t fd {memfd_create("sunshine-screencopy", MFD_CLOEXEC)};
      if (fd.el < 0 || ftruncate(fd.el, size) != 0) {
        return false;
      }
      bytes = mmap(nullptr, size, PROT_READ, MAP_SHARED, fd.el, 0);
      if (bytes == MAP_FAILED) {
        return false;
      }
      wayland_ptr<wl_shm_pool, wl_shm_pool_destroy> pool {wl_shm_create_pool(shm, fd.el, size)};
      if (!pool) {
        return false;
      }
      buffer.reset(wl_shm_pool_create_buffer(pool.get(), 0, info.width, info.height, info.stride, info.format));
      return static_cast<bool>(buffer);
    }

    buffer_info_t info;
    wayland_ptr<wl_buffer, wl_buffer_destroy> buffer;
    void *bytes {MAP_FAILED};
    size_t size {};
  };

  struct img_t: platf::img_t {
    ~img_t() override {
      delete[] data;
    }
  };

  class wlr_ram_t: public platf::display_t {
  public:
    bool init(platf::mem_type_e type, const std::string &name, const video::config_t &config) {
      target_name = name;
      if (!connection.open(true)) {
        BOOST_LOG(error) << "[wlgrab] Cannot initialize Wayland SHM screencopy."sv;
        return false;
      }
      for (const auto &[id, monitor] : connection.monitors) {
        if (monitor.name == target_name) {
          output_id = id;
          break;
        }
      }
      const auto *monitor = selected_monitor();
      if (!monitor || monitor->width <= 0 || monitor->height <= 0 ||
          monitor->width > std::numeric_limits<int32_t>::max() / pixel_size ||
          monitor->transform != WL_OUTPUT_TRANSFORM_NORMAL ||
          monitor->logical.width <= 0 || monitor->logical.height <= 0) {
        BOOST_LOG(error) << "[wlgrab] Output ["sv << target_name << "] is absent or has unsupported geometry."sv;
        return false;
      }

      geometry = monitor->logical;
      layout = desktop_layout();
      if (layout.width <= 0 || layout.height <= 0) {
        return false;
      }
      width = monitor->width;
      height = monitor->height;
      offset_x = geometry.x - layout.x;
      offset_y = geometry.y - layout.y;
      logical_width = geometry.width;
      logical_height = geometry.height;
      env_logical_width = env_width = layout.width;
      env_logical_height = env_height = layout.height;

      delay = video::capture_frame_interval(config);
      mem_type = type;
      BOOST_LOG(info) << "[wlgrab] Capturing ["sv << target_name << "] at "sv << width << 'x' << height;
      return true;
    }

    status_t capture(const push_captured_image_cb_t &push, const pull_free_image_cb_t &pull, bool *cursor) override {
      auto next_frame = clock_t::now();
      sleep_overshoot_logger.reset();
      for (;;) {
        platf::handle_pacing(next_frame, delay, sleep_overshoot_logger);
        std::shared_ptr<platf::img_t> img;
        const auto status = snapshot(pull, img, *cursor);
        if (status != status_t::ok && status != status_t::timeout) {
          return status;
        }
        if (!push(std::move(img), status == status_t::ok)) {
          return status_t::ok;
        }
      }
    }

    std::unique_ptr<platf::avcodec_encode_device_t> make_avcodec_encode_device(platf::pix_fmt_e) override {
#ifdef SUNSHINE_BUILD_VAAPI
      if (mem_type == platf::mem_type_e::vaapi) {
        return va::make_avcodec_encode_device(width, height, false);
      }
#endif
#ifdef SUNSHINE_BUILD_CUDA
      if (mem_type == platf::mem_type_e::cuda) {
        return cuda::make_avcodec_encode_device(width, height, false);
      }
#endif
      return std::make_unique<platf::avcodec_encode_device_t>();
    }

    std::shared_ptr<platf::img_t> alloc_img() override {
      auto img = std::make_shared<img_t>();
      img->width = width;
      img->height = height;
      img->pixel_pitch = pixel_size;
      img->row_pitch = width * pixel_size;
      img->data = new uint8_t[static_cast<size_t>(img->row_pitch) * height];
      return img;
    }

    int dummy_img(platf::img_t *img) override {
      std::memset(img->data, 0, static_cast<size_t>(img->row_pitch) * img->height);
      return 0;
    }

  private:
    const monitor_t *selected_monitor() const {
      const auto it = connection.monitors.find(output_id);
      if (it == connection.monitors.end() || it->second.name != target_name) {
        return nullptr;
      }
      return &it->second;
    }

    geometry_t desktop_layout() const {
      int left = geometry.x;
      int top = geometry.y;
      int64_t right = static_cast<int64_t>(geometry.x) + geometry.width;
      int64_t bottom = static_cast<int64_t>(geometry.y) + geometry.height;
      for (const auto &entry : connection.monitors) {
        const auto &logical = entry.second.logical;
        if (logical.width > 0 && logical.height > 0) {
          left = std::min(left, logical.x);
          top = std::min(top, logical.y);
          right = std::max(right, static_cast<int64_t>(logical.x) + logical.width);
          bottom = std::max(bottom, static_cast<int64_t>(logical.y) + logical.height);
        }
      }
      if (right - left > std::numeric_limits<int>::max() || bottom - top > std::numeric_limits<int>::max()) {
        return {};
      }
      return {left, top, static_cast<int>(right - left), static_cast<int>(bottom - top)};
    }

    status_t snapshot(const pull_free_image_cb_t &pull, std::shared_ptr<platf::img_t> &img, bool cursor) {
      const auto *monitor = selected_monitor();
      if (!monitor) {
        return status_t::reinit;
      }
      wayland_ptr<zwlr_screencopy_frame_v1, zwlr_screencopy_frame_v1_destroy> frame {
        zwlr_screencopy_manager_v1_capture_output(connection.screencopy.get(), cursor, monitor->output.get()),
      };
      if (!frame) {
        return status_t::error;
      }
      advertised = {};
      frame_status.reset();
      y_invert = false;
      zwlr_screencopy_frame_v1_add_listener(frame.get(), &listener, this);

      const auto status = connection.wait(clock_t::now() + wayland_timeout, [&] {
        return frame_status.has_value() || !selected_monitor();
      });

      monitor = selected_monitor();
      if (!monitor || monitor->width != width || monitor->height != height ||
          monitor->transform != WL_OUTPUT_TRANSFORM_NORMAL ||
          monitor->logical != geometry || desktop_layout() != layout) {
        return status_t::reinit;
      }
      const auto result = status == status_t::ok ? frame_status.value_or(status_t::error) : status;
      if (result != status_t::ok) {
        // A copy in flight can still write to its old buffer after a timeout.
        buffer.reset();
        return result;
      }
      frame.reset();
      if (!pull(img)) {
        return status_t::interrupted;
      }

      const auto *pixels = static_cast<const uint8_t *>(buffer->bytes);
      for (int row = 0; row < height; ++row) {
        const auto source_row = y_invert ? height - 1 - row : row;
        const auto *source = pixels + static_cast<size_t>(source_row) * buffer->info.stride;
        auto *dest = img->data + static_cast<size_t>(row) * img->row_pitch;
        if (buffer->info.is_bgr()) {
          // Wayland XRGB/ARGB already has the B, G, R byte order Sunshine reads.
          std::memcpy(dest, source, img->row_pitch);
        } else {
          for (int x = 0; x < width; ++x, source += pixel_size, dest += pixel_size) {
            dest[0] = source[2];
            dest[1] = source[1];
            dest[2] = source[0];
            dest[3] = source[3];
          }
        }
      }
      img->frame_timestamp = ready_time;
      return status_t::ok;
    }

    void copy(zwlr_screencopy_frame_v1 *frame) {
      if (!advertised.is_bgr() && !advertised.is_rgb()) {
        BOOST_LOG(error) << "[wlgrab] Compositor did not offer a supported SHM format."sv;
        frame_status = status_t::error;
        return;
      }
      if (advertised.width != static_cast<uint32_t>(width) || advertised.height != static_cast<uint32_t>(height)) {
        frame_status = status_t::reinit;
        return;
      }
      if (!buffer || buffer->info != advertised) {
        auto next = std::make_unique<shm_buffer_t>();
        if (!next->init(connection.shm.get(), advertised)) {
          BOOST_LOG(error) << "[wlgrab] Cannot allocate the screencopy SHM buffer."sv;
          frame_status = status_t::error;
          return;
        }
        buffer = std::move(next);
      }
      zwlr_screencopy_frame_v1_copy(frame, buffer->buffer.get());
    }

    connection_t connection;
    uint32_t output_id {};
    std::string target_name;
    geometry_t geometry;
    geometry_t layout;
    platf::mem_type_e mem_type {};
    std::chrono::nanoseconds delay {};
    std::unique_ptr<shm_buffer_t> buffer;
    buffer_info_t advertised;
    std::optional<status_t> frame_status;
    clock_t::time_point ready_time;
    bool y_invert {};

    static constexpr zwlr_screencopy_frame_v1_listener listener {
      .buffer = [](void *data, zwlr_screencopy_frame_v1 *, uint32_t format, uint32_t width, uint32_t height, uint32_t stride) {
        static_cast<wlr_ram_t *>(data)->advertised = {format, width, height, stride};
      },
      .flags = [](void *data, zwlr_screencopy_frame_v1 *, uint32_t flags) {
        static_cast<wlr_ram_t *>(data)->y_invert = flags & ZWLR_SCREENCOPY_FRAME_V1_FLAGS_Y_INVERT;
      },
      .ready = [](void *data, zwlr_screencopy_frame_v1 *, uint32_t, uint32_t, uint32_t) {
        auto &capture = *static_cast<wlr_ram_t *>(data);
        // Wayland does not guarantee that the server uses our monotonic clock.
        capture.ready_time = clock_t::now();
        capture.frame_status = status_t::ok;
      },
      .failed = [](void *data, zwlr_screencopy_frame_v1 *) {
        static_cast<wlr_ram_t *>(data)->frame_status = status_t::reinit;
      },
      .damage = [](void *, zwlr_screencopy_frame_v1 *, uint32_t, uint32_t, uint32_t, uint32_t) {},
      .linux_dmabuf = [](void *, zwlr_screencopy_frame_v1 *, uint32_t, uint32_t, uint32_t) {},
      .buffer_done = [](void *data, zwlr_screencopy_frame_v1 *frame) {
        static_cast<wlr_ram_t *>(data)->copy(frame);
      },
    };

  };
}  // namespace

namespace platf {
  std::shared_ptr<display_t> wl_display(mem_type_e type, const std::string &name, const video::config_t &stream_config) {
    if (config::video.output_name.empty() || name != config::video.output_name ||
        (type != mem_type_e::system && type != mem_type_e::vaapi && type != mem_type_e::cuda)) {
      return nullptr;
    }
    auto capture = std::make_shared<wlr_ram_t>();
    if (!capture->init(type, name, stream_config)) {
      return nullptr;
    }
    return capture;
  }

  std::vector<std::string> wl_display_names() {
    connection_t connection;
    if (config::video.output_name.empty() || !connection.open(false)) {
      return {};
    }
    // The configured output can appear after Sunshine checks for backend support.
    return {config::video.output_name};
  }
}  // namespace platf
