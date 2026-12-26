// CFLAGS: -framework AppKit -framework UserNotifications
// Sends the desktop a notification of each kind and a link, for tests/desktop/run.sh, which stands in for the desktop.
#import <AppKit/AppKit.h>
#import <UserNotifications/UserNotifications.h>

static void showTheme(const char *when) {
    NSAppearanceName name = [[NSApp effectiveAppearance] bestMatchFromAppearancesWithNames: @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    printf("THEME %s %s\n", when, [name isEqual: NSAppearanceNameDarkAqua] ? "dark" : "light");
    fflush(stdout);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSUserNotification *old = [[NSUserNotification alloc] init];
        old.title = @"Old kind";
        old.informativeText = @"from NSUserNotification";
        [[NSUserNotificationCenter defaultUserNotificationCenter] deliverNotification: old];

        UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
        [center requestAuthorizationWithOptions: UNAuthorizationOptionAlert completionHandler: ^(BOOL granted, NSError *error) {
            printf("granted %d\n", granted);
            UNMutableNotificationContent *content = [[UNMutableNotificationContent alloc] init];
            content.title = @"New kind";
            content.body = @"from UNUserNotificationCenter";
            NSURL *picture = [NSURL fileURLWithPath: @"/var/tmp/anyon-desktop-test.png"];
            [[NSData dataWithBytes: "x" length: 1] writeToURL: picture atomically: NO];
            UNNotificationAttachment *attachment = [UNNotificationAttachment attachmentWithIdentifier: @"p" URL: picture options: nil error: NULL];
            if (attachment != nil)
                content.attachments = @[attachment];
            [center addNotificationRequest: [UNNotificationRequest requestWithIdentifier: @"one" content: content trigger: nil]
                     withCompletionHandler: ^(NSError *e) { printf("added, error %s\n", [[e description] UTF8String]); }];
        }];
        printf("opened %d\n", [[NSWorkspace sharedWorkspace] openURL: [NSURL URLWithString: @"https://example.org/page"]]);
        showTheme("at first");
        for (int i = 1; i <= 2; i++) { // fake_desktop.py changes its theme when it is asked for these
            [[NSWorkspace sharedWorkspace] openURL: [NSURL URLWithString: i == 1 ? @"https://example.org/dark" : @"https://example.org/light"]];
            [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 3]];
            showTheme(i == 1 ? "then" : "last");
        }
    }
    return 0;
}
