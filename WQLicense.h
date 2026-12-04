//
//  WQLicense.h
//  S禾锦助手 — 幺幺零网络验证接入
//
//  卡密授权模块：签名鉴权、静默激活、心跳、响应验签、状态持久化。
//  仅负责数据层；弹窗与入口拦截在 main.m 中完成。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, WQLicenseState) {
    WQLicenseStateUnknown = 0,   // 尚未验证
    WQLicenseStateActive,        // 已授权
    WQLicenseStateTrial,         // 试用中
    WQLicenseStateUnauthorized,  // 未激活 / 过期 / 冻结 / 禁止运行
};

FOUNDATION_EXPORT NSNotificationName const WQLicenseDidChangeNotification;
// 心跳/校验判定授权失效（到期、冻结、禁止运行）时发出，界面层据此强制弹出激活窗。
FOUNDATION_EXPORT NSNotificationName const WQLicenseDidExpireNotification;

@interface WQLicenseInfo : NSObject
@property (nonatomic, assign) WQLicenseState state;
@property (nonatomic, copy, nullable) NSString *expireTime;
@property (nonatomic, copy, nullable) NSString *message;
@property (nonatomic, copy, nullable) NSString *notice;
@property (nonatomic, copy, nullable) NSString *popupAnnouncement;
@property (nonatomic, copy, nullable) NSString *buyLink;
@property (nonatomic, copy, nullable) NSString *contactLink;
@property (nonatomic, copy, nullable) NSString *contactInfo;
@property (nonatomic, assign) NSInteger heartbeatInterval;
@property (nonatomic, copy, nullable) NSString *lastSuccessAt;
@property (nonatomic, copy, nullable) NSString *version;
@property (nonatomic, strong, nullable) NSDictionary<NSString *, id> *remoteVars;
@property (nonatomic, strong, nullable) NSDictionary<NSString *, id> *popupDiy;
@end

@interface WQLicense : NSObject

+ (instancetype)shared;

// 基于内存状态的快速判断（未验证/过期/冻结均为 NO）。
@property (nonatomic, readonly) BOOL authorized;
@property (nonatomic, strong, readonly, nullable) WQLicenseInfo *info;
@property (nonatomic, copy, readonly, nullable) NSString *deviceId;
@property (nonatomic, copy, readonly, nullable) NSString *savedCard;

// 启动时调用：/api/init（带已保存卡密则静默激活）。completion 在主线程。
- (void)refreshWithCompletion:(nullable void (^)(WQLicenseInfo *info, NSString * _Nullable error))completion;

// 用户输入卡密后调用：/api/activate。completion 在主线程。
- (void)activateWithCard:(NSString *)card
              completion:(nullable void (^)(WQLicenseInfo *info, NSString * _Nullable error))completion;

- (void)startHeartbeat;
- (void)stopHeartbeat;

// 回到前台/需要时主动发起一次心跳校验（后台 NSTimer 会被系统挂起，必须补一次）。
- (void)recheckNow;

@end

NS_ASSUME_NONNULL_END
