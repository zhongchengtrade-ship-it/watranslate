// WATranslate.xm  —  WhatsApp 气泡实时翻译（双向 / 点击切换原文）
// iOS 17.3.1 · RootHide / Dopamine rootless · arm64e
//
// 日志前缀 [WATranslate]，用 Console 或 Filza 看 /var/mobile/Library/Logs/

#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#define TR_TAG 0x57A7A

static NSString *const kTargetLang = @"zh-CN";   // 目标语言，改这里
static NSMutableDictionary *gCache  = nil;
static dispatch_queue_t     gQueue  = NULL;

#pragma mark - 日志

static void TRLog(NSString *fmt, ...) {
    va_list a; va_start(a, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:a];
    va_end(a);
    NSLog(@"[WATranslate] %@", s);
}

#pragma mark - 翻译引擎

// Google 免费接口；要换后端只改这个函数
static void TRTranslate(NSString *text, void (^done)(NSString *out)) {
    if (!text.length) { done(nil); return; }
    if (!gCache) gCache = [NSMutableDictionary new];

    @synchronized (gCache) {
        NSString *hit = gCache[text];
        if (hit) { done(hit); return; }
    }

    // 正确的 URL 编码：URLQueryAllowed 不含 & = ? / + # % 的转义，这里补齐
    NSMutableCharacterSet *cs = [[NSCharacterSet URLQueryAllowedCharacterSet] mutableCopy];
    [cs removeCharactersInString:@"&=?/+%#"];

    NSString *enc = [text stringByAddingPercentEncodingWithAllowedCharacters:cs];
    if (!enc) enc = @"";

    NSString *urlStr = [NSString stringWithFormat:
        @"https://translate.googleapis.com/translate_a/single"
        @"?client=gtx&sl=auto&tl=%@&dt=t&q=%@", kTargetLang, enc];

    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) { done(nil); return; }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 12;
    req.HTTPShouldHandleCookies = NO;
    [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 17_3 like Mac OS X)" forHTTPHeaderField:@"User-Agent"];

    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithRequest:req
      completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (err || !data.length) {
            TRLog(@"net fail: %@", err.localizedDescription ?: @"empty");
            done(nil); return;
        }
        NSError *je = nil;
        id j = [NSJSONSerialization JSONObjectWithData:data options:0 error:&je];
        if (je || ![j isKindOfClass:[NSArray class]] || !((NSArray *)j).count) {
            done(nil); return;
        }
        NSArray *segs = ((NSArray *)j)[0];
        if (![segs isKindOfClass:[NSArray class]]) { done(nil); return; }

        NSMutableString *out = [NSMutableString string];
        for (id g in segs) {
            if ([g isKindOfClass:[NSArray class]] && ((NSArray *)g).count) {
                id s0 = ((NSArray *)g)[0];
                if ([s0 isKindOfClass:[NSString class]]) [out appendString:s0];
            }
        }
        NSString *res = out.length ? [out copy] : nil;
        if (res) { @synchronized (gCache) { gCache[text] = res; } }
        done(res);
      }];
    [t resume];
}

#pragma mark - 译文 Label

@interface TRLabel : UILabel
@end

@implementation TRLabel
- (instancetype)initWithFrame:(CGRect)f {
    if (self = [super initWithFrame:f]) {
        self.numberOfLines = 0;
        self.font = [UIFont systemFontOfSize:14 weight:UIFontWeightRegular];
        self.textColor = [UIColor systemTealColor];
        self.userInteractionEnabled = YES;
        self.backgroundColor = [UIColor clearColor];
        self.lineBreakMode = NSLineBreakByWordWrapping;
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc]
            initWithTarget:self action:@selector(tr_toggle)]];
    }
    return self;
}

- (void)tr_toggle {
    NSString *o = objc_getAssociatedObject(self, "tr_orig");
    NSString *t = objc_getAssociatedObject(self, "tr_trans");
    if (!o || !t) return;
    BOOL showingTrans = [self.text isEqualToString:t];
    self.text = showingTrans ? o : t;
    self.textColor = showingTrans ? [UIColor secondaryLabelColor] : [UIColor systemTealColor];
}
@end

#pragma mark - 扫描

// 向上找一层“气泡容器”：包含 ≥1 个多行 UILabel 的视图
static UIView *TRBubbleHost(UIView *v) {
    UIView *p = v;
    for (int i = 0; i < 4 && p; i++) {
        NSInteger labels = 0;
        for (UIView *s in p.subviews) {
            if ([s isKindOfClass:[UILabel class]]) labels++;
        }
        if (labels >= 1 && p.subviews.count <= 8) return p;
        p = p.superview;
    }
    return v;
}

static void TRProcess(UIView *content) {
    if (!content) return;

    // 取最长的那个 UILabel 当正文（跳过时间戳、已读、小图标文字）
    UILabel *body = nil;
    CGFloat best = 0;
    for (UIView *v in content.subviews) {
        if (![v isKindOfClass:[UILabel class]]) continue;
        UILabel *l = (UILabel *)v;
        if (![l.text isKindOfClass:[NSString class]]) continue;
        if (l.text.length < 2) continue;
        CGFloat w = l.bounds.size.width * MAX(1, l.bounds.size.height);
        if (w > best) { best = w; body = l; }
    }
    if (!body) return;

    NSString *src = [body.text copy];
    if (src.length < 2) return;

    // 纯表情 / 纯标点跳过
    NSCharacterSet *blank = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    if (![[src stringByTrimmingCharactersInSet:blank] length]) return;

    UIView *host = TRBubbleHost(content);

    // 已有译文行
    if ([host viewWithTag:TR_TAG]) return;

    // 以正文文本哈希去重，避免 cell 复用重复插
    NSString *key = [NSString stringWithFormat:@"%lu", (unsigned long)src.hash];
    if (objc_getAssociatedObject(host, "tr_key") &&
        [[objc_getAssociatedObject(host, "tr_key") description] isEqual:key]) return;
    objc_setAssociatedObject(host, "tr_key", key, OBJC_ASSOCIATION_COPY);

    TRLabel *lab = [TRLabel new];
    lab.tag = TR_TAG;
    lab.text = @"翻译中…";
    lab.textColor = [UIColor secondaryLabelColor];
    lab.translatesAutoresizingMaskIntoConstraints = NO;

    [host addSubview:lab];
    [NSLayoutConstraint activateConstraints:@[
        [lab.leadingAnchor  constraintEqualToAnchor:body.leadingAnchor],
        [lab.trailingAnchor constraintEqualToAnchor:body.trailingAnchor],
        [lab.topAnchor      constraintEqualToAnchor:body.bottomAnchor constant:3],
    ]];

    TRTranslate(src, ^(NSString *out) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (![lab isDescendantOfView:host]) return;
            if (!out || !out.length || [out isEqualToString:src]) {
                [lab removeFromSuperview];
                return;
            }
            lab.text = out;
            lab.textColor = [UIColor systemTealColor];
            objc_setAssociatedObject(lab, "tr_orig",  src, OBJC_ASSOCIATION_COPY);
            objc_setAssociatedObject(lab, "tr_trans", out, OBJC_ASSOCIATION_COPY);
            [host setNeedsLayout];
            [host layoutIfNeeded];
        });
    });
}

static void TRScanView(UIView *v, int depth) {
    if (!v || depth > 24) return;
    @autoreleasepool {
        if ([v isKindOfClass:[UICollectionViewCell class]] ||
            [v isKindOfClass:[UITableViewCell class]]) {
            @try { TRProcess(v.contentView); } @catch (NSException *e) {
                TRLog(@"scan exc: %@", e.reason);
            }
        }
        for (UIView *s in v.subviews) TRScanView(s, depth + 1);
    }
}

#pragma mark - Hook

// 方案 A：cell 布局完扫一次（覆盖绝大多数情况）
%hook UICollectionViewCell
- (void)layoutSubviews {
    %orig;
    @try { TRProcess(self.contentView); } @catch (NSException *e) {}
}
%end

%hook UITableViewCell
- (void)layoutSubviews {
    %orig;
    @try { TRProcess(self.contentView); } @catch (NSException *e) {}
}
%end

// 方案 B：兜底，窗口层变化时整树扫一次（节流 0.6s）
%hook UIWindow
- (void)layoutSubviews {
    %orig;
    static CFAbsoluteTime last = 0;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - last < 0.6) return;
    last = now;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        @try { TRScanView(self, 0); } @catch (NSException *e) {}
    });
}
%end

#pragma mark - 入口

%ctor {
    gQueue = dispatch_queue_create("com.yg.watranslate", DISPATCH_QUEUE_CONCURRENT);
    TRLog(@"loaded v1.0.0 · lang=%@ · pid=%d", kTargetLang, getpid());
}
