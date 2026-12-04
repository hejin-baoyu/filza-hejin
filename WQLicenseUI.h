//
//  WQLicenseUI.h
//  S禾锦助手 — 授权界面与功能拦截
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// 启动时调用一次：拉取授权状态，未授权则弹出激活窗口。
void wq_license_bootstrap(void);

// 核心功能入口统一调用：已授权则执行 action，否则弹出激活窗口。
// 返回 YES 表示已放行。
BOOL wq_license_gate(UIViewController *host, void (^ _Nullable action)(void));

// 主动弹出激活窗口（DIY HTML 或默认卡密弹窗）。
void wq_license_present_auth(UIViewController * _Nullable host);

NS_ASSUME_NONNULL_END
