//
//  WQLicense.m
//  S禾锦助手 — 幺幺零网络验证接入
//

#import "WQLicense.h"
#import "WQLicenseDiag.h"
#import <CommonCrypto/CommonDigest.h>

NSNotificationName const WQLicenseDidChangeNotification = @"WQLicenseDidChangeNotification";
NSNotificationName const WQLicenseDidExpireNotification = @"WQLicenseDidExpireNotification";

// 服务端 JSON 里的 null 会变成 NSNull；直接对它调用 .length / .integerValue
// 会抛 unrecognized selector，点击激活瞬间闪退。所有服务端字段统一清洗。
static id wq_license_clean(id value)
{
    if (!value || [value isKindOfClass:NSNull.class]) return nil;
    return value;
}

static NSString *wq_license_str(id value)
{
    id v = wq_license_clean(value);
    if (!v) return nil;
    if ([v isKindOfClass:NSString.class]) return (NSString *)v;
    if ([v isKindOfClass:NSNumber.class]) return [(NSNumber *)v stringValue];
    return [v description];
}

// 解析服务器下发的到期时间并判断是否已过期。兼容常见格式：
// 纯秒级/毫秒级时间戳、"2026-12-03 10:00:00"、"2026-12-03T10:00:00+08:00"、
// "2026/12/03 10:00:00"、"2026-12-03"。解析不出来一律返回 NO（不误锁）。
static BOOL wq_license_is_expired(id value)
{
    NSString *text = wq_license_str(value);
    if (!text.length) return NO;
    text = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    NSCharacterSet *digits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"];
    BOOL allDigits = text.length > 0;
    for (NSUInteger i = 0; i < text.length; i++) {
        if (![digits characterIsMember:[text characterAtIndex:i]]) { allDigits = NO; break; }
    }
    NSTimeInterval expiry = 0;
    if (allDigits) {
        double v = text.doubleValue;
        if (v > 100000000000.0) v /= 1000.0;   // 毫秒时间戳
        expiry = v;
    } else {
        NSArray *formats = @[
            @"yyyy-MM-dd HH:mm:ss", @"yyyy-MM-dd'T'HH:mm:ssZ", @"yyyy-MM-dd'T'HH:mm:ss",
            @"yyyy/MM/dd HH:mm:ss", @"yyyy-MM-dd", @"yyyy/MM/dd"
        ];
        NSDateFormatter *fmt = [NSDateFormatter new];
        fmt.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
        for (NSString *f in formats) {
            fmt.dateFormat = f;
            NSDate *d = [fmt dateFromString:text];
            if (d) { expiry = d.timeIntervalSince1970; break; }
        }
    }
    if (expiry <= 0) return NO;
    return [[NSDate date] timeIntervalSince1970] >= expiry;
}

static NSString * const kWQLicenseBase    = @"https://yz.1108.top/api";
static NSString * const kWQLicenseAppKey  = @"aafe2e0ced95ca4030188635eb5a1435";
static NSString * const kWQLicenseSecret  = @"7094f8bde0ef1217a33e456b7478413489ef72804f4acc2a938b833807c9f0cd";
static NSString * const kWQLicensePlatform = @"ios";

static NSString * const kWQLicenseDeviceKey = @"wq.license.device_id";
static NSString * const kWQLicenseCardKey   = @"wq.license.card_code";
static NSString * const kWQLicenseCacheKey  = @"wq.license.cached_info";

// ===== 设备码 / 卡密 / 授权缓存：跨卸载持久化 =====
// 层级：沙盒外 plist（越狱设备卸载 App 不删） → Keychain（系统级，卸载保留） → NSUserDefaults（兼容旧版）
// 这样"删除软件重装"后仍使用同一 device_id 与同一卡密，服务端按已绑定设备静默激活。
static NSString * const kWQLicenseStoreService = @"com.hejin.license.store";

static NSString *wq_license_store_path(void)
{
    static NSString *path = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSArray *candidates = @[
            @"/var/mobile/Library/Preferences/com.hejin.license.store.plist",
            @"/private/var/mobile/Library/Preferences/com.hejin.license.store.plist",
            @"/var/lib/hejin/license.store.plist"
        ];
        NSFileManager *fm = NSFileManager.defaultManager;
        for (NSString *candidate in candidates) {
            if ([fm isWritableFileAtPath:[candidate stringByDeletingLastPathComponent]]) { path = candidate; break; }
        }
        if (!path) path = candidates.firstObject;
    });
    return path;
}

static NSMutableDictionary *wq_license_store_dict(void)
{
    NSDictionary *disk = [NSDictionary dictionaryWithContentsOfFile:wq_license_store_path()];
    return disk ? [disk mutableCopy] : [NSMutableDictionary dictionary];
}

static NSString *wq_license_keychain_get(NSString *key)
{
    if (!key.length) return nil;
    NSDictionary *query = @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                            (__bridge id)kSecAttrService: kWQLicenseStoreService,
                            (__bridge id)kSecAttrAccount: key,
                            (__bridge id)kSecReturnData: @YES,
                            (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne};
    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    if (status != errSecSuccess || !result) return nil;
    NSData *data = CFBridgingRelease(result);
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

static void wq_license_keychain_set(NSString *key, NSString *value)
{
    if (!key.length) return;
    NSDictionary *base = @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                           (__bridge id)kSecAttrService: kWQLicenseStoreService,
                           (__bridge id)kSecAttrAccount: key};
    if (!value.length) { SecItemDelete((__bridge CFDictionaryRef)base); return; }
    NSDictionary *attrs = @{(__bridge id)kSecValueData: [value dataUsingEncoding:NSUTF8StringEncoding],
                            (__bridge id)kSecAttrAccessible: (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly};
    if (wq_license_keychain_get(key)) {
        SecItemUpdate((__bridge CFDictionaryRef)base, (__bridge CFDictionaryRef)attrs);
    } else {
        NSMutableDictionary *add = [base mutableCopy];
        [add addEntriesFromDictionary:attrs];
        SecItemAdd((__bridge CFDictionaryRef)add, NULL);
    }
}

// alsoDefaults=NO 用于缓存信息（NSUserDefaults 里继续保留字典结构，兼容旧版）。
static NSString *wq_license_persist_get(NSString *key)
{
    if (!key.length) return nil;
    NSMutableDictionary *store = wq_license_store_dict();
    NSString *value = store[key];
    if ([value isKindOfClass:NSString.class] && value.length) return value;
    value = wq_license_keychain_get(key);
    if (value.length) return value;
    value = [NSUserDefaults.standardUserDefaults stringForKey:key];
    return value.length ? value : nil;
}

static void wq_license_persist_set(NSString *key, NSString *value, BOOL alsoDefaults)
{
    if (!key.length) return;
    if (alsoDefaults) {
        if (value.length) [NSUserDefaults.standardUserDefaults setObject:value forKey:key];
        else [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
    }
    wq_license_keychain_set(key, value);
    NSMutableDictionary *store = wq_license_store_dict();
    if (value.length) store[key] = value;
    else [store removeObjectForKey:key];
    [store writeToFile:wq_license_store_path() atomically:YES];
}

// 本地缓存是否仍可用：已授权、未过期、且最近一次服务端成功验证在 7 天内。
static BOOL wq_license_cache_usable(WQLicenseInfo *info)
{
    if (!info) return NO;
    if (info.state != WQLicenseStateActive && info.state != WQLicenseStateTrial) return NO;
    NSString *expire = info.expireTime;
    if (expire.length) {
        NSDateFormatter *fmt = [NSDateFormatter new];
        fmt.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
        fmt.dateFormat = @"yyyy-MM-dd HH:mm:ss";
        NSDate *date = [fmt dateFromString:expire];
        if (date && [date timeIntervalSince1970] < [[NSDate date] timeIntervalSince1970]) return NO;
    }
    NSTimeInterval last = info.lastSuccessAt.doubleValue;
    if (last > 0 && [[NSDate date] timeIntervalSince1970] - last > 7 * 24 * 3600) return NO;
    return YES;
}

// 服务端是否给出"明确的失效判定"。文档 v2.1：
// /heartbeat 返回 code:1（冻结/过期/解绑/试用到期）、403（应用冻结）、401（AppKey 无效）必须立即停止运行。
// 这类权威判定不能用本地缓存容错吞掉，否则表现为"卡密冻结/到期后不弹激活，重启才出现"。
// 只有没拿到服务端明确应答（网络错误、无 sign 的模糊失败、验签失败）才走本地缓存容错。
static BOOL wq_license_is_definitive_deny(NSDictionary *json, NSInteger code)
{
    if (code == 1 || code == 401 || code == 403 || code == 404) return YES;
    // code==0 但 msg 明确表达失效/冻结时同样视为权威判定（部分服务端版本这样返回）。
    NSString *msg = wq_license_str(json[@"msg"]);
    if (msg.length) {
        NSArray *denyWords = @[@"冻结",@"过期",@"到期",@"解绑",@"失效",@"无效",@"已被使用",
                               @"已使用",@"禁止",@"停用",@"封禁",@"终止",@"试用已到期"];
        for (NSString *w in denyWords) {
            if ([msg rangeOfString:w].location != NSNotFound) return YES;
        }
    }
    return NO;
}

static NSString *wq_license_sha256(NSString *text)
{
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (NSUInteger i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", digest[i]];
    return hex;
}

// 签名：sha256(app_key + app_secret + timestamp + nonce)
static NSDictionary *wq_license_auth_params(void)
{
    NSString *ts = [NSString stringWithFormat:@"%lld", (long long)[[NSDate date] timeIntervalSince1970]];
    NSString *nonce = [[[NSUUID UUID] UUIDString] stringByReplacingOccurrencesOfString:@"-" withString:@""];
    if (nonce.length > 16) nonce = [nonce substringToIndex:16];
    NSString *raw = [NSString stringWithFormat:@"%@%@%@%@", kWQLicenseAppKey, kWQLicenseSecret, ts, nonce];
    return @{@"app_key": kWQLicenseAppKey,
             @"timestamp": ts,
             @"nonce": nonce,
             @"sign": wq_license_sha256(raw),
             @"platform": kWQLicensePlatform};
}

// 响应验签：1108 文档 v2.1 —— 按 sign 长度硬判算法（32 位=MD5，其余=SHA256）。
// 旧版硬编码 SHA256，服务器偶发返回 32 位 MD5 sign 时会误判失败，
// 继而触发 UI 的"换一种卡密格式重试"，才出现"卡密已被使用"的误报。
static BOOL wq_license_verify_response(NSDictionary *json)
{
    NSString *sign = wq_license_str(json[@"sign"]);
    if (!sign.length) return NO;
    NSDictionary *data = [json[@"data"] isKindOfClass:NSDictionary.class] ? json[@"data"] : @{};
    NSString *code = wq_license_str(json[@"code"]) ?: @"";
    NSString *status = wq_license_str(data[@"status"]) ?: @"";
    NSString *expire = wq_license_str(data[@"expire_time"]) ?: @"";
    NSString *secret = [kWQLicenseSecret stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *raw = [NSString stringWithFormat:@"%@%@%@%@", code, status, expire, secret];
    NSData *rawData = [raw dataUsingEncoding:NSUTF8StringEncoding];
    NSString *expect = nil;
    if (sign.length == 32) {
        unsigned char digest[CC_MD5_DIGEST_LENGTH];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        CC_MD5(rawData.bytes, (CC_LONG)rawData.length, digest);
#pragma clang diagnostic pop
        NSMutableString *hex = [NSMutableString stringWithCapacity:CC_MD5_DIGEST_LENGTH * 2];
        for (NSUInteger i = 0; i < CC_MD5_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", digest[i]];
        expect = hex;
    } else {
        expect = wq_license_sha256(raw);
    }
    return [sign.lowercaseString isEqualToString:expect.lowercaseString];
}

static void wq_license_post(NSString *path, NSDictionary *payload,
                            void (^completion)(NSDictionary * _Nullable json, NSString * _Nullable error))
{
    NSURL *url = [NSURL URLWithString:[kWQLicenseBase stringByAppendingString:path]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                      cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                  timeoutInterval:20];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    NSError *encodeError = nil;
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&encodeError];
    if (encodeError || !req.HTTPBody) {
        completion(nil, encodeError.localizedDescription ?: @"请求编码失败");
        return;
    }
    NSURLSession *session = [NSURLSession sharedSession];
    [[session dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse * __unused response, NSError *error) {
        if (error) { completion(nil, error.localizedDescription); return; }
        NSError *parseError = nil;
        id object = [NSJSONSerialization JSONObjectWithData:data ?: [NSData data] options:0 error:&parseError];
        if (![object isKindOfClass:NSDictionary.class]) {
            completion(nil, parseError.localizedDescription ?: @"响应格式错误");
            return;
        }
        completion((NSDictionary *)object, nil);
    }] resume];
}

@implementation WQLicenseInfo
@end

@interface WQLicense ()
@property (nonatomic, strong, nullable) WQLicenseInfo *info;
@property (nonatomic, strong, nullable) NSTimer *heartbeatTimer;
@property (nonatomic, assign) BOOL heartbeatInFlight;
@property (nonatomic, assign) NSInteger consecutiveFailures;
@property (nonatomic, assign) BOOL activating;
@end

@implementation WQLicense

+ (instancetype)shared
{
    static WQLicense *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ instance = [WQLicense new]; });
    return instance;
}

- (instancetype)init
{
    if ((self = [super init])) {
        _info = [WQLicenseInfo new];
        _info.state = WQLicenseStateUnknown;
    }
    return self;
}

- (BOOL)authorized
{
    return self.info.state == WQLicenseStateActive || self.info.state == WQLicenseStateTrial;
}

- (NSString *)deviceId
{
    NSString *device = wq_license_persist_get(kWQLicenseDeviceKey);
    if (!device.length) {
        device = [NSUUID UUID].UUIDString;
        wq_license_persist_set(kWQLicenseDeviceKey, device, YES);
        wq_diag_log(@"new device_id generated: %@", device);
    }
    return device;
}

- (NSString *)savedCard
{
    return wq_license_persist_get(kWQLicenseCardKey) ?: @"";
}

- (void)setSavedCard:(NSString *)card
{
    wq_license_persist_set(kWQLicenseCardKey, card.length ? card : nil, YES);
}

- (void)cacheInfo
{
    WQLicenseInfo *info = self.info;
    if (!info) return;
    NSMutableDictionary *cached = [NSMutableDictionary dictionary];
    cached[@"state"] = @(info.state);
    if (info.expireTime) cached[@"expireTime"] = info.expireTime;
    if (info.message) cached[@"message"] = info.message;
    if (info.notice) cached[@"notice"] = info.notice;
    if (info.popupAnnouncement) cached[@"popupAnnouncement"] = info.popupAnnouncement;
    if (info.buyLink) cached[@"buyLink"] = info.buyLink;
    if (info.contactLink) cached[@"contactLink"] = info.contactLink;
    if (info.contactInfo) cached[@"contactInfo"] = info.contactInfo;
    if (info.version) cached[@"version"] = info.version;
    if (info.lastSuccessAt) cached[@"lastSuccessAt"] = info.lastSuccessAt;
    if (info.remoteVars) cached[@"remoteVars"] = info.remoteVars;
    if (info.popupDiy) cached[@"popupDiy"] = info.popupDiy;
    [NSUserDefaults.standardUserDefaults setObject:cached forKey:kWQLicenseCacheKey];
    NSData *json = [NSJSONSerialization dataWithJSONObject:cached options:0 error:nil];
    if (json.length) {
        NSString *text = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
        wq_license_persist_set(kWQLicenseCacheKey, text, NO);
    }
}

- (WQLicenseInfo *)loadCachedInfo
{
    NSDictionary *cached = [NSUserDefaults.standardUserDefaults dictionaryForKey:kWQLicenseCacheKey];
    if (![cached isKindOfClass:NSDictionary.class]) {
        NSString *text = wq_license_persist_get(kWQLicenseCacheKey);
        NSData *json = [text dataUsingEncoding:NSUTF8StringEncoding];
        id object = json ? [NSJSONSerialization JSONObjectWithData:json options:0 error:nil] : nil;
        if ([object isKindOfClass:NSDictionary.class]) cached = object;
    }
    if (![cached isKindOfClass:NSDictionary.class]) return nil;
    WQLicenseInfo *info = [WQLicenseInfo new];
    info.state = (WQLicenseState)[cached[@"state"] integerValue];
    info.expireTime = cached[@"expireTime"];
    info.message = cached[@"message"];
    info.notice = cached[@"notice"];
    info.popupAnnouncement = cached[@"popupAnnouncement"];
    info.buyLink = cached[@"buyLink"];
    info.contactLink = cached[@"contactLink"];
    info.contactInfo = cached[@"contactInfo"];
    info.version = cached[@"version"];
    info.lastSuccessAt = wq_license_str(cached[@"lastSuccessAt"]);
    info.remoteVars = cached[@"remoteVars"];
    info.popupDiy = cached[@"popupDiy"];
    return info;
}

// 把接口 data 映射为界面需要的字段；remote_vars 内置开关优先级最高。
- (void)applyData:(NSDictionary *)data toInfo:(WQLicenseInfo *)info code:(NSInteger)code
{
    NSString *status = wq_license_str(data[@"status"]) ?: @"";
    if ([status isEqualToString:@"active"]) info.state = WQLicenseStateActive;
    else if ([status isEqualToString:@"trial"]) info.state = WQLicenseStateTrial;
    else if (code == 0 && !status.length && wq_license_str(data[@"expires_at"]).length) info.state = WQLicenseStateActive;
    else info.state = WQLicenseStateUnauthorized;

    info.expireTime = wq_license_str(data[@"expire_time"]) ?: wq_license_str(data[@"expires_at"]);
    info.notice = wq_license_str(data[@"notice"]);
    info.popupAnnouncement = wq_license_str(data[@"popup_announcement"]);
    info.buyLink = wq_license_str(data[@"buy_link"]);
    info.contactLink = wq_license_str(data[@"contact_link"]);
    info.contactInfo = wq_license_str(data[@"contact_info"]);
    info.version = wq_license_str(data[@"version"]);
    info.remoteVars = wq_license_clean(data[@"remote_vars"]);
    info.popupDiy = wq_license_clean(data[@"popup_diy"]);
    NSInteger interval = [wq_license_str(data[@"heartbeat_interval"]) integerValue];
    info.heartbeatInterval = interval > 0 ? interval : 60;

    NSDictionary *remote = wq_license_clean(data[@"remote_vars"]);
    if ([remote isKindOfClass:NSDictionary.class]) {
        if ([wq_license_clean(remote[@"maintenance"]) boolValue]) {
            info.state = WQLicenseStateUnauthorized;
            info.message = wq_license_str(remote[@"maintenance_text"]) ?: @"系统维护中，请稍后再试";
        }
        id allow = wq_license_clean(remote[@"allow_run"]);
        if (allow != nil && ![allow boolValue]) {
            info.state = WQLicenseStateUnauthorized;
            info.message = wq_license_str(remote[@"deny_text"]) ?: @"暂时无法运行";
        }
    }
}

- (void)refreshWithCompletion:(void (^)(WQLicenseInfo *, NSString *))completion
{
    NSMutableDictionary *payload = [wq_license_auth_params() mutableCopy];
    payload[@"device_id"] = self.deviceId;
    payload[@"card_code"] = self.savedCard;
    payload[@"is_auto"] = @YES;
    NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    if (version.length) payload[@"current_version"] = version;

    __weak typeof(self) weakSelf = self;
    wq_license_post(@"/init", payload, ^(NSDictionary *json, NSString *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) self = weakSelf;
            if (!self) return;
            if (error) {
                // 网络异常时沿用上次缓存状态，避免已授权用户被误锁。
                WQLicenseInfo *cached = [self loadCachedInfo];
                if (wq_license_cache_usable(cached)) {
                    self.info = cached;
                    [self startHeartbeat];
                } else if (cached) {
                    self.info = cached;
                }
                if (completion) completion(self.info, error);
                return;
            }
            NSInteger code = [wq_license_str(json[@"code"]) integerValue];
            id rawData = wq_license_clean(json[@"data"]);
            NSDictionary *data = [rawData isKindOfClass:NSDictionary.class] ? rawData : @{};
            BOOL hasSign = wq_license_clean(json[@"sign"]) != nil;
            BOOL valid = code == 0 && (!hasSign || wq_license_verify_response(json));
            WQLicenseInfo *info = [WQLicenseInfo new];
            info.message = wq_license_str(json[@"msg"]);
            if (valid) {
                [self applyData:data toInfo:info code:code];
                if (info.state == WQLicenseStateActive || info.state == WQLicenseStateTrial) {
                    if (!info.message.length) info.message = @"验证成功";
                    info.lastSuccessAt = [NSString stringWithFormat:@"%.0f", [[NSDate date] timeIntervalSince1970]];
                }
            } else {
                // 服务端明确判定失败（冻结/到期/解绑/应用关停）时立即失效，绝不能被本地缓存吞掉；
                // 只有验签失败/接口抖动这类"不确定"情况才沿用本机缓存，避免偶发误锁。
                WQLicenseInfo *cached = nil;
                if (!wq_license_is_definitive_deny(json, code)) cached = [self loadCachedInfo];
                if (wq_license_cache_usable(cached) && self.savedCard.length) {
                    cached.message = @"已使用本机授权记录（设备码已绑定）";
                    self.info = cached;
                    info = cached;
                } else {
                    info.state = WQLicenseStateUnauthorized;
                    if (!info.message.length) info.message = hasSign ? @"授权数据校验失败" : (wq_license_str(json[@"msg"]) ?: @"验证失败");
                }
            }
            self.info = info;
            self.consecutiveFailures = 0;
            [self cacheInfo];
            if (self.authorized) [self startHeartbeat]; else [self stopHeartbeat];
            [[NSNotificationCenter defaultCenter] postNotificationName:WQLicenseDidChangeNotification object:self];
            if (completion) completion(info, nil);
        });
    });
}

- (void)activateWithCard:(NSString *)card completion:(void (^)(WQLicenseInfo *, NSString *))completion
{
    // DIY 页面自带点击逻辑 + 我们注入的监听可能同时 postMessage，造成两次
    // 并发激活；两个回调都要 present，UIKit 抛 "presentation in progress" 闪退。
    // 只放行第一次，后续直接忽略。
    if (self.activating) {
        wq_diag_log(@"activate ignored: already in flight");
        return;
    }
    self.activating = YES;
    wq_diag_log(@"activate start, card length=%lu", (unsigned long)card.length);

    NSMutableDictionary *payload = [wq_license_auth_params() mutableCopy];
    payload[@"device_id"] = self.deviceId;
    payload[@"code"] = card ?: @"";

    __weak typeof(self) weakSelf = self;
    wq_license_post(@"/activate", payload, ^(NSDictionary *json, NSString *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) self = weakSelf;
            if (!self) return;
            self.activating = NO;
            __block BOOL finished = NO;
            void (^finish)(WQLicenseInfo *, NSString *) = ^(WQLicenseInfo *i, NSString *e) {
                if (finished) return;
                finished = YES;
                if (completion) completion(i, e);
            };
            if (error) {
                wq_diag_log(@"activate network error: %@", error);
                finish(self.info, error);
                return;
            }
            NSInteger code = [wq_license_str(json[@"code"]) integerValue];
            id rawData = wq_license_clean(json[@"data"]);
            NSDictionary *data = [rawData isKindOfClass:NSDictionary.class] ? rawData : @{};
            BOOL hasSign = wq_license_clean(json[@"sign"]) != nil;
            BOOL valid = code == 0 && (!hasSign || wq_license_verify_response(json));
            WQLicenseInfo *info = [WQLicenseInfo new];
            info.message = wq_license_str(json[@"msg"]);
            if (valid) {
                [self applyData:data toInfo:info code:code];
                if (info.state == WQLicenseStateActive || info.state == WQLicenseStateTrial) {
                    [self setSavedCard:card];
                    info.lastSuccessAt = [NSString stringWithFormat:@"%.0f", [[NSDate date] timeIntervalSince1970]];
                    if (!info.message.length) info.message = @"激活成功";
                }
            } else {
                info.state = WQLicenseStateUnauthorized;
                if (!info.message.length) info.message = @"激活失败";
            }
            wq_diag_log(@"activate done: code=%ld state=%ld msg=%@", (long)code, (long)info.state, info.message ?: @"(nil)");
            self.info = info;
            self.consecutiveFailures = 0;
            [self cacheInfo];
            if (self.authorized) [self startHeartbeat]; else [self stopHeartbeat];
            [[NSNotificationCenter defaultCenter] postNotificationName:WQLicenseDidChangeNotification object:self];
            finish(info, nil);
        });
    });
}

- (void)lockdownWithMessage:(NSString *)message
{
    // 到期/失效：无论前台后台都立刻把内存状态锁死，并广播专用通知让界面强制弹激活窗。
    // 后台时 wq_license_present_auth 会跳过 present，回到前台由 bootstrap 的检查兜底。
    WQLicenseInfo *info = self.info ?: [WQLicenseInfo new];
    info.state = WQLicenseStateUnauthorized;
    if (message.length) info.message = message;
    self.info = info;
    self.consecutiveFailures = 0;
    [self cacheInfo];
    [self stopHeartbeat];
    wq_diag_log(@"license LOCKDOWN: %@", message ?: @"(no msg)");
    [[NSNotificationCenter defaultCenter] postNotificationName:WQLicenseDidChangeNotification object:self];
    [[NSNotificationCenter defaultCenter] postNotificationName:WQLicenseDidExpireNotification object:self];
}

// 心跳：按文档 v2.1，服务端明确判定失效必须立即锁定并弹激活窗。
// 本地缓存容错只在"没拿到服务端明确应答"（网络错误 / 验签失败 / 模糊失败）时启用，
// 绝不吞掉冻结、到期、解绑、应用关停这类权威判定——否则只有杀掉后台重启才会弹激活。
- (void)heartbeatOnce
{
    if (self.heartbeatInFlight || !self.authorized) return;
    self.heartbeatInFlight = YES;
    NSMutableDictionary *payload = [wq_license_auth_params() mutableCopy];
    payload[@"device_id"] = self.deviceId;
    payload[@"code"] = self.savedCard;

    __weak typeof(self) weakSelf = self;
    wq_license_post(@"/heartbeat", payload, ^(NSDictionary *json, NSString *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) self = weakSelf;
            if (!self) return;
            self.heartbeatInFlight = NO;
            // 网络抖动不立即锁定，等下次心跳；只有服务端明确应答才处理。
            if (error) {
                wq_diag_log(@"heartbeat network error: %@", error);
                return;
            }

            NSInteger code = [wq_license_str(json[@"code"]) integerValue];
            id rawData = wq_license_clean(json[@"data"]);
            NSDictionary *data = [rawData isKindOfClass:NSDictionary.class] ? rawData : @{};
            NSString *msg = wq_license_str(json[@"msg"]);
            NSString *expire = wq_license_str(data[@"expires_at"]) ?: wq_license_str(data[@"expire_time"]);
            BOOL hasSign = wq_license_clean(json[@"sign"]) != nil;

            // 服务端在心跳里也可能下发 status / remote_vars，必须和 /init 一样重新判定。
            WQLicenseInfo *probe = [WQLicenseInfo new];
            [self applyData:data toInfo:probe code:code];
            NSString *status = wq_license_str(data[@"status"]);

            NSString *lockMsg = nil;
            BOOL definitive = wq_license_is_definitive_deny(json, code);
            if (definitive) {
                // code:1 / 403 / 401 / 404 或 msg 明确冻结到期：服务端权威判定，立即停止运行。
                lockMsg = msg.length ? msg : @"授权已失效，请重新激活";
            } else if (code != 0) {
                // 其他 code!=0：先用本地缓存容错判断，缓存不可用才锁（避免偶发误锁）。
                if (!wq_license_cache_usable(self.info)) {
                    lockMsg = msg.length ? msg : @"授权已失效，请重新激活";
                }
            } else if (status.length &&
                       ![status isEqualToString:@"active"] &&
                       ![status isEqualToString:@"trial"] &&
                       probe.state == WQLicenseStateUnauthorized) {
                // code==0 但带明确的非授权 status（expired/error/frozen 等）。
                lockMsg = msg.length ? msg : (probe.message.length ? probe.message : @"授权已到期，请重新激活");
            } else if (wq_license_is_expired(expire.length ? expire : self.info.expireTime)) {
                // 本地到期时间兜底：即使服务端仍回 code==0，到点也必须锁。
                lockMsg = @"授权已到期，请重新激活";
            }

            // 验签失败时不再给本地缓存放行：文档要求验签失败按未授权处理。
            // 这里只在 code==0 且响应带 sign 却验签不通过时，才回退到缓存，兼容接口抖动。
            if (code == 0 && hasSign && !wq_license_verify_response(json) && !definitive) {
                wq_diag_log(@"heartbeat sign verify failed, keep cache");
                return;
            }

            if (lockMsg) {
                // 单次即锁（不等 3 次），停心跳 + 广播通知，界面立即弹激活窗。
                self.consecutiveFailures = 0;
                WQLicenseInfo *info = self.info ?: [WQLicenseInfo new];
                if (expire.length) info.expireTime = expire;
                self.info = info;
                [self cacheInfo];
                [self lockdownWithMessage:lockMsg];
                return;
            }

            // 仍然有效：刷新到期时间与间隔，保持授权。
            self.consecutiveFailures = 0;
            WQLicenseInfo *info = self.info ?: [WQLicenseInfo new];
            if (expire.length) info.expireTime = expire;
            if (probe.heartbeatInterval > 0) info.heartbeatInterval = probe.heartbeatInterval;
            self.info = info;
            [self cacheInfo];
            wq_diag_log(@"heartbeat ok, expire=%@", expire ?: @"(none)");
        });
    });
}

- (void)startHeartbeat
{
    [self stopHeartbeat];
    NSInteger interval = self.info.heartbeatInterval > 0 ? self.info.heartbeatInterval : 60;
    if (interval < 10) interval = 10;   // 服务器当前下发 10 秒；设下限防抖动
    __weak typeof(self) weakSelf = self;
    self.heartbeatTimer = [NSTimer scheduledTimerWithTimeInterval:interval
                                                          repeats:YES
                                                            block:^(NSTimer * __unused timer) {
        [weakSelf heartbeatOnce];
    }];
}

- (void)stopHeartbeat
{
    [self.heartbeatTimer invalidate];
    self.heartbeatTimer = nil;
}

- (void)recheckNow
{
    // 后台时 NSTimer 被挂起，回到前台立刻补一次权威校验；
    // 若已处于未授权缓存态也重新拉一次 /init，确保到期信息同步。
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.heartbeatInFlight) return;
        if (!self.authorized) {
            // 已锁定：重新拉一次 /init，若服务端仍判定失效，再发一次到期通知，
            // 补上"后台期间锁定、回前台时激活窗未弹出"的缺口。
            [self refreshWithCompletion:^(WQLicenseInfo *__unused info, NSString *error) {
                if (!error && ![WQLicense shared].authorized) {
                    [[NSNotificationCenter defaultCenter] postNotificationName:WQLicenseDidExpireNotification object:self];
                }
            }];
        } else {
            [self heartbeatOnce];
        }
    });
}

@end
