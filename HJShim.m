//
//  HJShim.m
//  S禾锦助手 for Filza — compatibility layer
//

#import "HJShim.h"

dispatch_queue_t wq_io(void)
{
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("com.hejin.filza.io", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

BOOL wq_deleting_allowed(void)
{
    return YES;
}

UIViewController *HJTopViewController(void)
{
    UIApplication *app = UIApplication.sharedApplication;
    UIWindow *keyWindow = nil;
    for (UIScene *scene in app.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        if (scene.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isKeyWindow) { keyWindow = window; break; }
        }
        if (keyWindow) break;
    }
    if (!keyWindow) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        keyWindow = app.keyWindow;
#pragma clang diagnostic pop
    }
    UIViewController *top = keyWindow.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) {
        top = top.presentedViewController;
    }
    return top;
}

void wq_alert(UIViewController *host, NSString *title, NSString *message)
{
    UIViewController *target = host ?: HJTopViewController();
    if (!target || target.presentedViewController) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                  message:message
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
    [target presentViewController:alert animated:YES completion:nil];
}

void HJOpenLink(NSString *urlString)
{
    if (!urlString.length) return;
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) return;
    NSString *scheme = url.scheme.lowercaseString;
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) return;
    if ([UIApplication.sharedApplication canOpenURL:url]) {
        [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
    }
}
