#import <Cocoa/Cocoa.h>

// Only the two fixed state changes request administrator rights.
static NSDictionary *status(void) {
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@CLI];
    task.arguments = @[@"status", @"--json"];
    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    if (![task launchAndReturnError:nil]) return nil;
    NSData *data = [pipe.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];
    return [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
}

@interface Menu : NSObject <NSMenuDelegate>
@property(strong) NSStatusItem *item;
@property(strong) NSDictionary *snapshot;
@property BOOL busy;
@end

@implementation Menu
- (void)refresh {
    if (self.busy) return;
    self.busy = YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSDictionary *info = status();
        dispatch_async(dispatch_get_main_queue(), ^{
            self.snapshot = info;
            self.busy = NO;
            BOOL online = [info[@"Self"][@"Online"] boolValue];
            NSString *symbol = online ? @"point.3.connected.trianglepath.dotted" : @"network.slash";
            NSImage *image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:@"Tailscale"];
            self.item.button.image = image ?: [NSImage imageWithSystemSymbolName:@"network" accessibilityDescription:@"Tailscale"];
            self.item.button.toolTip = online ? @"Tailscale · Connecté" : @"Tailscale · Hors ligne";
        });
    });
}

- (void)add:(NSString *)title to:(NSMenu *)menu action:(SEL)action value:(NSString *)value {
    NSMenuItem *entry = [menu addItemWithTitle:title action:action keyEquivalent:@""];
    entry.target = self;
    entry.representedObject = value;
}

- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu removeAllItems];
    NSDictionary *info = self.snapshot;
    NSString *state = info[@"BackendState"];
    BOOL running = [state isEqual:@"Running"];
    NSString *label = running ? ([info[@"Self"][@"Online"] boolValue] ? @"Connecté" : @"Reconnexion…") :
        ([state isEqual:@"Stopped"] ? @"Déconnecté" : (state ?: @"Indisponible"));
    [self add:[@"Tailscale · " stringByAppendingString:label] to:menu action:NULL value:nil];
    NSString *ip = [info[@"TailscaleIPs"] firstObject];
    if (ip) [self add:[@"Copier mon IP · " stringByAppendingString:ip] to:menu action:@selector(copyIP:) value:ip];
    if (running || [state isEqual:@"Stopped"]) {
        [self add:running ? @"Se déconnecter" : @"Se connecter" to:menu action:@selector(toggle:) value:state];
    }
    NSMenu *peers = [[NSMenu alloc] initWithTitle:@"Appareils"];
    for (NSDictionary *peer in [info[@"Peer"] allValues]) {
        NSString *address = [peer[@"TailscaleIPs"] firstObject];
        if (![peer[@"Online"] boolValue] || !address) continue;
        [self add:[NSString stringWithFormat:@"%@ · %@", peer[@"HostName"], address]
               to:peers action:@selector(copyIP:) value:address];
    }
    if (peers.numberOfItems) {
        [self add:@"Appareils en ligne · Copier l’IP" to:menu action:NULL value:nil];
        menu.itemArray.lastObject.submenu = peers;
    }
    [menu addItem:[NSMenuItem separatorItem]];
    [self add:@"Console Tailscale…" to:menu action:@selector(console:) value:nil];
    [self add:@"Actualiser" to:menu action:@selector(update:) value:nil];
}

- (void)copyIP:(NSMenuItem *)sender {
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard setString:sender.representedObject forType:NSPasteboardTypeString];
}
- (void)console:(id)sender {
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"https://login.tailscale.com/admin/machines"]];
}
- (void)update:(id)sender { [self refresh]; }
- (void)toggle:(NSMenuItem *)sender {
    NSString *verb = [sender.representedObject isEqual:@"Running"] ? @"down" : @"up --timeout=15s";
    NSString *source = [NSString stringWithFormat:@"do shell script \"%s %@\" with administrator privileges", CLI, verb];
    NSDictionary *error = nil;
    [[[NSAppleScript alloc] initWithSource:source] executeAndReturnError:&error];
    if (error && [error[NSAppleScriptErrorNumber] integerValue] != -128) {
        NSAlert *alert = [NSAlert new];
        alert.messageText = @"Tailscale";
        alert.informativeText = error[NSAppleScriptErrorMessage] ?: @"Échec de la commande.";
        [alert runModal];
    }
    [self refresh];
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
        Menu *controller = [Menu new];
        controller.item = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
        controller.item.menu = [[NSMenu alloc] initWithTitle:@"Tailscale"];
        controller.item.menu.delegate = controller;
        [controller refresh];
        [NSTimer scheduledTimerWithTimeInterval:15 repeats:YES block:^(NSTimer *timer) {
            [controller refresh];
        }];
        [NSApp run];
    }
    return 0;
}
