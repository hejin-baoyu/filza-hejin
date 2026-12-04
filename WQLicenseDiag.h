//
//  WQLicenseDiag.h
//  S禾锦助手 — 授权排障日志
//

#import <Foundation/Foundation.h>

// 安装全局异常捕获；崩溃原因写入 App Group 共享目录 HEJIN_DEBUG。
void wq_diag_install(void);

// 关键节点打点，追加到 HEJIN_DEBUG/trace.log。
void wq_diag_log(NSString *format, ...);

// 上次是否发生过崩溃 / 崩溃摘要。
BOOL wq_diag_has_crash(void);
NSString *wq_diag_crash_brief(void);
void wq_diag_clear_crash(void);
