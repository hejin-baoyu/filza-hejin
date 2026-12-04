//
//  HJNewUI.h
//  禾锦助手 — 新版原生 UIKit 界面（深色玻璃卡片 / 青蓝发光 / 彩色矢量图标）
//
//  对标 UI 设计原型 index.html（定稿）：
//   · 打开即功能页，无首页、无底部 tabbar
//   · 10 项设置卡片，单列通栏一条一行，iPad 横竖屏自适应
//   · 三类交互弹层：选项 / 紧凑滑块 / 数值输入
//   · 右上角激活按钮，激活后左侧显示到期时间（精确到分钟）
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// 直接修改游戏存档（不删除、不从服务器补回）。必须在后台线程调用。
// 成功返回用户可见报告；失败返回 nil 并写入 errorText。
NSString *_Nullable HJApplyWideAngle(BOOL enabled, NSString *_Nullable *_Nullable errorText);
NSString *_Nullable HJApplyWideAngleValue(NSInteger value, NSString *_Nullable *_Nullable errorText);
NSString *_Nullable HJApplyScreenLightness(NSInteger value, NSString *_Nullable *_Nullable errorText);
NSString *_Nullable HJApplySprintSensitivity(NSInteger value, NSString *_Nullable *_Nullable errorText);
NSString *_Nullable HJApplyGyroscopeSensitivity(NSInteger value, NSString *_Nullable *_Nullable errorText);
NSString *_Nullable HJApplyQualityPreset(NSString *option, NSString *_Nullable *_Nullable errorText);
NSString *_Nullable HJApplyTeamQuality(NSString *option, NSString *_Nullable *_Nullable errorText);
NSString *_Nullable HJApplyIniCVar(NSString *key, NSString *value, NSString *_Nullable *_Nullable errorText);

// 新版功能主页面（替代原 HJHomeVC + HJTabController，直接全屏展示）
@interface HJNewHomeVC : UIViewController
@end

NS_ASSUME_NONNULL_END
