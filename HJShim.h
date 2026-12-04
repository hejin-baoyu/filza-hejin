//
//  HJShim.h
//  S禾锦助手 for Filza — compatibility layer for the WQ Files license UI
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// WQ Files marks literal user-facing strings with WQVerbatim so they are not
// passed through its localization table again. In the tweak every string is
// already a literal, so the macro is an identity function.
#define WQVerbatim(x) (x)

NS_ASSUME_NONNULL_BEGIN

// Main-thread alert used by the ported license screens.
void wq_alert(UIViewController *host, NSString *title, NSString *_Nullable message);

// Serial background queue for file operations.
dispatch_queue_t wq_io(void);

// Delete gate (always on in the Filza build, kept for API compatibility).
BOOL wq_deleting_allowed(void);

// Topmost presented view controller of the foreground scene.
UIViewController *_Nullable HJTopViewController(void);

// Open a link in Safari / system browser.
void HJOpenLink(NSString *_Nullable urlString);

NS_ASSUME_NONNULL_END
