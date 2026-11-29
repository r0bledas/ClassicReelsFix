#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>

// MARK: - Settings Keys (All OFF by default)

static NSString *const kCRFHideFeedReelsKey            = @"crf2_hideFeedReels";
static NSString *const kCRFHideEndOfFeedKey            = @"crf2_hideEndOfFeed";
static NSString *const kCRFHideFeedSpinnerKey          = @"crf2_hideFeedSpinner";
static NSString *const kCRFMergedStoriesMsgsKey        = @"crf2_mergedStoriesMessages";
static NSString *const kCRFHideMergedNotesDropdownKey  = @"crf2_hideMergedNotesDropdown";
static NSString *const kCRFNotesCollapsedKey           = @"crf2_notesCollapsed";
static NSString *const kCRFShowMessagesTabKey          = @"crf2_showMessagesTab";
static NSString *const kCRFStartOnMessagesKey          = @"crf2_startOnMessagesTab";
static NSString *const kCRFHideTopCreateKey            = @"crf2_hideTopCreateButton";
static NSString *const kCRFHideDMCallsKey              = @"crf2_hideDMCalls";
static NSString *const kCRFHideDMBlendKey              = @"crf2_hideDMBlend";
static NSString *const kCRFHideDMLabelKey              = @"crf2_hideDMLabel";

static BOOL crf_boolPref(NSString *key) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    id val = [defaults objectForKey:key];
    if (val != nil) {
        return [defaults boolForKey:key];
    }
    return NO;
}

// Reads Regram's actual settings store: [[[RGSettingsManager sharedInstance] saver] objectForKey:key]
static BOOL crf_regramBoolPref(NSString *key) {
    @try {
        Class mgrCls = objc_getClass("RGSettingsManager");
        if (mgrCls) {
            SEL sharedSel = NSSelectorFromString(@"sharedInstance");
            if ([mgrCls respondsToSelector:sharedSel]) {
                id mgr = ((id (*)(id, SEL))objc_msgSend)(mgrCls, sharedSel);
                SEL saverSel = NSSelectorFromString(@"saver");
                if (mgr && [mgr respondsToSelector:saverSel]) {
                    id saver = ((id (*)(id, SEL))objc_msgSend)(mgr, saverSel);
                    SEL objSel = NSSelectorFromString(@"objectForKey:");
                    if (saver && [saver respondsToSelector:objSel]) {
                        id val = ((id (*)(id, SEL, id))objc_msgSend)(saver, objSel, key);
                        if ([val respondsToSelector:@selector(boolValue)]) {
                            return [val boolValue];
                        }
                    }
                }
            }
        }
    } @catch (__unused NSException *ex) {
    }
    return [[NSUserDefaults standardUserDefaults] boolForKey:key];
}

static void crf_setRegramBoolPref(NSString *key, BOOL value) {
    @try {
        Class mgrCls = objc_getClass("RGSettingsManager");
        if (mgrCls) {
            SEL sharedSel = NSSelectorFromString(@"sharedInstance");
            if ([mgrCls respondsToSelector:sharedSel]) {
                id mgr = ((id (*)(id, SEL))objc_msgSend)(mgrCls, sharedSel);
                SEL saverSel = NSSelectorFromString(@"saver");
                if (mgr && [mgr respondsToSelector:saverSel]) {
                    id saver = ((id (*)(id, SEL))objc_msgSend)(mgr, saverSel);
                    SEL setSel = NSSelectorFromString(@"setObject:forKey:");
                    if (saver && [saver respondsToSelector:setSel]) {
                        ((void (*)(id, SEL, id, id))objc_msgSend)(saver, setSel, @(value), key);
                    }
                }
            }
        }
    } @catch (__unused NSException *ex) {
    }
    [[NSUserDefaults standardUserDefaults] setBool:value forKey:key];
}

// Syncs Notes collapsed state 2-way with Regram's "Hide DM Active Bar" (rgHideDMNotesTray)
static BOOL crf_isNotesCollapsed(void) {
    @try {
        Class mgrCls = objc_getClass("RGSettingsManager");
        SEL sharedSel = NSSelectorFromString(@"sharedInstance");
        if (mgrCls && [mgrCls respondsToSelector:sharedSel]) {
            id mgr = ((id (*)(id, SEL))objc_msgSend)(mgrCls, sharedSel);
            SEL saverSel = NSSelectorFromString(@"saver");
            if (mgr && [mgr respondsToSelector:saverSel]) {
                id saver = ((id (*)(id, SEL))objc_msgSend)(mgr, saverSel);
                SEL objSel = NSSelectorFromString(@"objectForKey:");
                if (saver && [saver respondsToSelector:objSel]) {
                    id val = ((id (*)(id, SEL, id))objc_msgSend)(saver, objSel, @"rgHideDMNotesTray");
                    if ([val respondsToSelector:@selector(boolValue)]) {
                        return [val boolValue];
                    }
                    return NO;
                }
            }
        }
    } @catch (__unused NSException *ex) {
    }
    return crf_boolPref(kCRFNotesCollapsedKey);
}

static void crf_setNotesCollapsed(BOOL collapsed) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:collapsed forKey:kCRFNotesCollapsedKey];
    crf_setRegramBoolPref(@"rgHideDMNotesTray", collapsed);
    [defaults synchronize];
}

// MARK: - Unified Stories Hairline Separator + Collapsible Notes Dropdown View

@interface CRFStoriesDividerView : UIView
@property (nonatomic, strong) UIView *leftLine;
@property (nonatomic, strong) UIView *rightLine;
@property (nonatomic, strong) UIButton *pillButton;
@property (nonatomic, strong) UIView *capsuleView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIImageView *chevronView;
@property (nonatomic, copy) void (^onToggleNotes)(void);
- (void)refreshStateAnimated:(BOOL)animated;
@end

@implementation CRFStoriesDividerView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = NO;

        UIColor *lineColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
            return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
                ? [UIColor colorWithWhite:1.0 alpha:0.15]
                : [UIColor colorWithWhite:0.0 alpha:0.12];
        }];

        UIColor *capsuleBg = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
            return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
                ? [UIColor colorWithWhite:1.0 alpha:0.08]
                : [UIColor colorWithWhite:0.0 alpha:0.05];
        }];

        UIColor *textColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
            return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
                ? [UIColor colorWithWhite:1.0 alpha:0.75]
                : [UIColor colorWithWhite:0.0 alpha:0.68];
        }];

        _leftLine = [[UIView alloc] initWithFrame:CGRectZero];
        _leftLine.backgroundColor = lineColor;
        _leftLine.userInteractionEnabled = NO;
        [self addSubview:_leftLine];

        _rightLine = [[UIView alloc] initWithFrame:CGRectZero];
        _rightLine.backgroundColor = lineColor;
        _rightLine.userInteractionEnabled = NO;
        [self addSubview:_rightLine];

        _pillButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _pillButton.backgroundColor = [UIColor clearColor];
        [_pillButton addTarget:self action:@selector(_handlePillTap) forControlEvents:UIControlEventTouchUpInside];
        [_pillButton addTarget:self action:@selector(_handlePillTouchDown) forControlEvents:UIControlEventTouchDown];
        [_pillButton addTarget:self action:@selector(_handlePillTouchUp) forControlEvents:UIControlEventTouchCancel | UIControlEventTouchDragExit];
        [self addSubview:_pillButton];

        _capsuleView = [[UIView alloc] initWithFrame:CGRectZero];
        _capsuleView.backgroundColor = capsuleBg;
        _capsuleView.userInteractionEnabled = NO;
        _capsuleView.layer.cornerRadius = 9.0;
        if (@available(iOS 13.0, *)) {
            _capsuleView.layer.cornerCurve = kCACornerCurveContinuous;
        }
        _capsuleView.layer.borderWidth = 1.0 / MAX(1.0, [UIScreen mainScreen].scale);
        [_pillButton addSubview:_capsuleView];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.text = @"Notes";
        _titleLabel.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightMedium];
        _titleLabel.textColor = textColor;
        [_capsuleView addSubview:_titleLabel];

        _chevronView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _chevronView.tintColor = textColor;
        _chevronView.contentMode = UIViewContentModeScaleAspectFit;
        [_capsuleView addSubview:_chevronView];

        [self _updateBorderColor];
        [self refreshStateAnimated:NO];
    }
    return self;
}

- (void)_updateBorderColor {
    BOOL isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    _capsuleView.layer.borderColor = (isDark
        ? [UIColor colorWithWhite:1.0 alpha:0.16]
        : [UIColor colorWithWhite:0.0 alpha:0.12]).CGColor;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self _updateBorderColor];
}

- (void)_handlePillTouchDown {
    [UIView animateWithDuration:0.12 animations:^{
        self.capsuleView.transform = CGAffineTransformMakeScale(0.94, 0.94);
        self.capsuleView.alpha = 0.75;
    }];
}

- (void)_handlePillTouchUp {
    [UIView animateWithDuration:0.18 animations:^{
        self.capsuleView.transform = CGAffineTransformIdentity;
        self.capsuleView.alpha = 1.0;
    }];
}

- (void)_handlePillTap {
    [self _handlePillTouchUp];
    UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [gen impactOccurred];
    if (self.onToggleNotes) {
        self.onToggleNotes();
    }
}

- (void)refreshStateAnimated:(BOOL)animated {
    BOOL hideDropdown = crf_boolPref(kCRFHideMergedNotesDropdownKey);
    self.pillButton.hidden = hideDropdown;
    self.rightLine.hidden = hideDropdown;

    BOOL collapsed = crf_isNotesCollapsed();
    NSString *symName = collapsed ? @"chevron.down" : @"chevron.up";
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:9.0 weight:UIFontWeightSemibold];
    UIImage *img = [UIImage systemImageNamed:symName withConfiguration:cfg];

    if (animated) {
        [UIView transitionWithView:self.chevronView
                          duration:0.2
                           options:UIViewAnimationOptionTransitionCrossDissolve
                        animations:^{
                            self.chevronView.image = img;
                        }
                        completion:nil];
    } else {
        self.chevronView.image = img;
    }
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self _updateBorderColor];

    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat hairline = 1.0 / MAX(1.0, [UIScreen mainScreen].scale);

    if (crf_boolPref(kCRFHideMergedNotesDropdownKey)) {
        self.leftLine.frame = CGRectMake(0.0, (h - hairline) * 0.5, w, hairline);
        return;
    }

    [self.titleLabel sizeToFit];
    CGFloat labelW = ceil(self.titleLabel.bounds.size.width);
    CGFloat labelH = ceil(self.titleLabel.bounds.size.height);
    CGFloat iconSize = 10.0;
    CGFloat spacing = 4.0;
    CGFloat padX = 9.5;
    CGFloat capsuleH = 18.0;
    CGFloat capsuleW = padX + labelW + spacing + iconSize + padX;

    CGFloat buttonW = capsuleW + 24.0;
    CGFloat buttonH = MAX(h, 24.0);
    self.pillButton.frame = CGRectMake((w - buttonW) * 0.5, (h - buttonH) * 0.5, buttonW, buttonH);
    self.capsuleView.frame = CGRectMake((buttonW - capsuleW) * 0.5, (buttonH - capsuleH) * 0.5, capsuleW, capsuleH);
    self.capsuleView.layer.cornerRadius = capsuleH * 0.5;

    self.titleLabel.frame = CGRectMake(padX, (capsuleH - labelH) * 0.5, labelW, labelH);
    self.chevronView.frame = CGRectMake(padX + labelW + spacing, (capsuleH - iconSize) * 0.5, iconSize, iconSize);

    CGFloat gap = 8.0;
    CGFloat capsuleMinX = CGRectGetMinX(self.pillButton.frame) + CGRectGetMinX(self.capsuleView.frame);
    CGFloat capsuleMaxX = capsuleMinX + capsuleW;
    CGFloat lineY = (h - hairline) * 0.5;

    self.leftLine.frame = CGRectMake(0.0, lineY, MAX(0.0, capsuleMinX - gap), hairline);
    self.rightLine.frame = CGRectMake(MIN(w, capsuleMaxX + gap), lineY, MAX(0.0, w - (capsuleMaxX + gap)), hairline);
}

@end

// MARK: - Main Feed Reels, End-of-Feed, Spinner & Merged-Mode Post Filter

static BOOL crf_isClipsString(id val) {
    if (![val isKindOfClass:[NSString class]]) return NO;
    NSString *s = [(NSString *)val lowercaseString];
    return [s isEqualToString:@"clips"] || [s isEqualToString:@"reel"] ||
           [s isEqualToString:@"reels"] || [s containsString:@"sundial"];
}

static BOOL crf_isReelMediaObject(id obj) {
    if (!obj) return NO;

    NSString *clsName = NSStringFromClass([obj class]);
    if (clsName && ([clsName containsString:@"Clips"] ||
                    [clsName containsString:@"Sundial"] ||
                    [clsName containsString:@"Reels"])) {
        return YES;
    }

    SEL selRgIsReel = NSSelectorFromString(@"rgIsReelItem");
    if ([obj respondsToSelector:selRgIsReel]) {
        if (((BOOL (*)(id, SEL))objc_msgSend)(obj, selRgIsReel)) return YES;
    }

    SEL selRgProd = NSSelectorFromString(@"rgProductType");
    if ([obj respondsToSelector:selRgProd]) {
        if (crf_isClipsString(((id (*)(id, SEL))objc_msgSend)(obj, selRgProd))) return YES;
    }

    SEL selProdStr = NSSelectorFromString(@"productTypeString");
    if ([obj respondsToSelector:selProdStr]) {
        if (crf_isClipsString(((id (*)(id, SEL))objc_msgSend)(obj, selProdStr))) return YES;
    }

    static NSArray<NSString *> *boolSels = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        boolSels = @[@"isClipsMedia", @"isClips", @"isClipsV2Media", @"isSundialMedia"];
    });
    for (NSString *selName in boolSels) {
        SEL s = NSSelectorFromString(selName);
        if ([obj respondsToSelector:s]) {
            if (((BOOL (*)(id, SEL))objc_msgSend)(obj, s)) return YES;
        }
    }

    SEL selClipsMeta = NSSelectorFromString(@"clipsMetadata");
    if ([obj respondsToSelector:selClipsMeta]) {
        if (((id (*)(id, SEL))objc_msgSend)(obj, selClipsMeta) != nil) return YES;
    }

    return NO;
}

static BOOL crf_shouldHideFeedObject(id item) {
    if (!item) return NO;
    BOOL mergedMode  = crf_boolPref(kCRFMergedStoriesMsgsKey);
    BOOL hideReels   = mergedMode || crf_boolPref(kCRFHideFeedReelsKey);
    BOOL hideEOF     = mergedMode || crf_boolPref(kCRFHideEndOfFeedKey);
    BOOL hideSpinner = mergedMode || crf_boolPref(kCRFHideFeedSpinnerKey);
    if (!mergedMode && !hideReels && !hideEOF && !hideSpinner) return NO;

    @try {
        NSString *clsName = NSStringFromClass([item class]);

        // In Stories + Messages Merged Mode, keep ONLY the Stories Tray controller/model!
        if (mergedMode) {
            if (clsName && ([clsName isEqualToString:@"IGStoryDataController"] ||
                            [clsName containsString:@"StoryTray"] ||
                            [clsName containsString:@"StoriesTray"])) {
                return NO;
            }
            return YES;
        }

        if (clsName) {
            if (hideEOF && ([clsName containsString:@"EndOfFeedDemarcator"] ||
                            [clsName containsString:@"CaughtUp"])) {
                return YES;
            }
            if (hideSpinner && ([clsName isEqualToString:@"IGSpinnerLabelViewModel"] ||
                                [clsName containsString:@"SpinnerLabel"] ||
                                [clsName containsString:@"TailLoading"])) {
                return YES;
            }
            if (hideReels && ([clsName containsString:@"Clips"] ||
                              [clsName containsString:@"Sundial"] ||
                              [clsName containsString:@"Reels"])) {
                return YES;
            }
        }

        if (hideReels) {
            if (crf_isReelMediaObject(item)) return YES;

            static NSArray<NSString *> *unwrapSels = nil;
            static dispatch_once_t onceToken;
            dispatch_once(&onceToken, ^{
                unwrapSels = @[@"media", @"feedItem", @"igMedia", @"post", @"item", @"mediaItem", @"clipsItem"];
            });
            for (NSString *selName in unwrapSels) {
                SEL s = NSSelectorFromString(selName);
                if ([item respondsToSelector:s]) {
                    id inner = ((id (*)(id, SEL))objc_msgSend)(item, s);
                    if (inner && inner != item && crf_isReelMediaObject(inner)) {
                        return YES;
                    }
                }
            }
        }
    } @catch (__unused NSException *ex) {
        return NO;
    }
    return NO;
}

static IMP orig_objectsForListAdapter = NULL;

static id crf_objectsForListAdapter(id self, SEL _cmd, id listAdapter) {
    id (*origFn)(id, SEL, id) = (id (*)(id, SEL, id))orig_objectsForListAdapter;
    id result = origFn ? origFn(self, _cmd, listAdapter) : nil;
    if (![result isKindOfClass:[NSArray class]]) return result;

    if (!crf_boolPref(kCRFMergedStoriesMsgsKey) &&
        !crf_boolPref(kCRFHideFeedReelsKey) &&
        !crf_boolPref(kCRFHideEndOfFeedKey) &&
        !crf_boolPref(kCRFHideFeedSpinnerKey)) {
        return result;
    }

    NSArray *arr = (NSArray *)result;
    NSMutableArray *filtered = [NSMutableArray arrayWithCapacity:arr.count];
    for (id obj in arr) {
        if (!crf_shouldHideFeedObject(obj)) {
            [filtered addObject:obj];
        }
    }
    return filtered;
}

// MARK: - Direct Inbox Notes Tray Live Collapsible Filter (IGDirectInboxListAdapterDataSource)

static IMP orig_directInboxObjectsForListAdapter = NULL;

static id crf_directInboxObjectsForListAdapter(id self, SEL _cmd, id listAdapter) {
    id (*origFn)(id, SEL, id) = (id (*)(id, SEL, id))orig_directInboxObjectsForListAdapter;
    id result = origFn ? origFn(self, _cmd, listAdapter) : nil;
    if (![result isKindOfClass:[NSArray class]]) return result;

    if (!crf_isNotesCollapsed()) {
        return result;
    }

    NSArray *arr = (NSArray *)result;
    NSMutableArray *kept = [NSMutableArray arrayWithCapacity:arr.count];
    BOOL changed = NO;
    for (id obj in arr) {
        NSString *clsName = NSStringFromClass([obj class]);
        if (clsName && ([clsName isEqualToString:@"IGDirectNotesTrayRowViewModel"] ||
                        [clsName containsString:@"NotesTrayRow"])) {
            changed = YES;
            continue;
        }
        [kept addObject:obj];
    }
    return changed ? [kept copy] : result;
}

// MARK: - Pure ObjC Tab Surface Filtering (100% JIT-less Safe, Fixes Swipe-Through-Reels & Tab Highlight)

static NSArray *crf_filterHiddenTabSurfaces(NSArray *surfaces) {
    if (![surfaces isKindOfClass:[NSArray class]] || surfaces.count == 0) return surfaces;

    BOOL hideReels   = crf_regramBoolPref(@"rgHideTabReels");
    BOOL hideCamera  = crf_regramBoolPref(@"rgHideTabCamera");
    BOOL hideExplore = crf_regramBoolPref(@"rgHideTabExplore");
    if (!hideReels && !hideCamera && !hideExplore) {
        return surfaces;
    }

    @try {
        Class intentCls = objc_getClass("IGMainAppSurfaceIntent");
        id reelsSurface  = (intentCls && [intentCls respondsToSelector:NSSelectorFromString(@"discoverVideo")])
            ? ((id (*)(id, SEL))objc_msgSend)(intentCls, NSSelectorFromString(@"discoverVideo")) : nil;
        id cameraSurface = (intentCls && [intentCls respondsToSelector:NSSelectorFromString(@"posting")])
            ? ((id (*)(id, SEL))objc_msgSend)(intentCls, NSSelectorFromString(@"posting")) : nil;
        id exploreSurface = (intentCls && [intentCls respondsToSelector:NSSelectorFromString(@"explore")])
            ? ((id (*)(id, SEL))objc_msgSend)(intentCls, NSSelectorFromString(@"explore")) : nil;

        NSMutableArray *kept = [NSMutableArray arrayWithCapacity:surfaces.count];
        for (id s in surfaces) {
            NSString *desc = [[s description] lowercaseString];
            if (hideReels && ((reelsSurface && [s isEqual:reelsSurface]) ||
                              (desc && ([desc containsString:@"discovervideo"] ||
                                        [desc containsString:@"clips"] ||
                                        [desc containsString:@"sundial"] ||
                                        [desc containsString:@"reels"])))) {
                continue;
            }
            if (hideCamera && ((cameraSurface && [s isEqual:cameraSurface]) ||
                               (desc && [desc containsString:@"posting"]))) {
                continue;
            }
            if (hideExplore && ((exploreSurface && [s isEqual:exploreSurface]) ||
                                (desc && [desc containsString:@"explore"]))) {
                continue;
            }
            [kept addObject:s];
        }
        if (kept.count > 0 && kept.count != surfaces.count) {
            return [kept copy];
        }
    } @catch (__unused NSException *ex) {
    }
    return surfaces;
}

static void crf_pruneTabBarControllerSurfacesIvar(id tabBarVC) {
    if (!tabBarVC) return;
    @try {
        Ivar iv = class_getInstanceVariable([tabBarVC class], "_tabBarSurfaces");
        if (!iv) return;
        NSArray *cur = object_getIvar(tabBarVC, iv);
        NSArray *filtered = crf_filterHiddenTabSurfaces(cur);
        if (filtered && filtered != cur) {
            object_setIvar(tabBarVC, iv, filtered);
        }
    } @catch (__unused NSException *ex) {
    }
}

static IMP orig_tabBarInitBarButtons = NULL;
static IMP orig_tabBarInitVCs = NULL;
static IMP orig_tabBarSetupSwiping = NULL;
static IMP orig_tabBarAllSurfaces = NULL;
static IMP orig_swipeCoordInit = NULL;

static void crf_tabBarInitBarButtons(id self, SEL _cmd) {
    crf_pruneTabBarControllerSurfacesIvar(self);
    void (*origFn)(id, SEL) = (void (*)(id, SEL))orig_tabBarInitBarButtons;
    if (origFn) origFn(self, _cmd);
}

static void crf_tabBarInitVCs(id self, SEL _cmd) {
    crf_pruneTabBarControllerSurfacesIvar(self);
    void (*origFn)(id, SEL) = (void (*)(id, SEL))orig_tabBarInitVCs;
    if (origFn) origFn(self, _cmd);
}

static void crf_tabBarSetupSwiping(id self, SEL _cmd) {
    crf_pruneTabBarControllerSurfacesIvar(self);
    void (*origFn)(id, SEL) = (void (*)(id, SEL))orig_tabBarSetupSwiping;
    if (origFn) origFn(self, _cmd);
}

static id crf_tabBarAllSurfaces(id self, SEL _cmd) {
    id (*origFn)(id, SEL) = (id (*)(id, SEL))orig_tabBarAllSurfaces;
    id res = origFn ? origFn(self, _cmd) : nil;
    return crf_filterHiddenTabSurfaces(res);
}

static id crf_swipeCoordInit(id self, SEL _cmd, NSArray *surfaces, id parentVC, BOOL nestedFix, NSInteger displayMode, double fadeMult, BOOL haptics) {
    NSArray *filtered = crf_filterHiddenTabSurfaces(surfaces);
    id (*origFn)(id, SEL, id, id, BOOL, NSInteger, double, BOOL) =
        (id (*)(id, SEL, id, id, BOOL, NSInteger, double, BOOL))orig_swipeCoordInit;
    return origFn ? origFn(self, _cmd, filtered, parentVC, nestedFix, displayMode, fadeMult, haptics) : nil;
}

// MARK: - Native Direct Messages Tab & Swipeable Tabs (IGNavShuffleConfiguration)

static IMP orig_navShuffleWithLauncherSet = NULL;

static id crf_navShuffleWithLauncherSet(id self, SEL _cmd, id launcherSet) {
    id (*origFn)(id, SEL, id) = (id (*)(id, SEL, id))orig_navShuffleWithLauncherSet;
    id cfg = origFn ? origFn(self, _cmd, launcherSet) : nil;
    if (cfg && crf_boolPref(kCRFShowMessagesTabKey) && !crf_boolPref(kCRFMergedStoriesMsgsKey)) {
        Ivar iv = class_getInstanceVariable([cfg class], "tabOrdering");
        if (iv) {
            ptrdiff_t off = ivar_getOffset(iv);
            *(NSInteger *)((uint8_t *)(__bridge void *)cfg + off) = 1;
        }
    }
    return cfg;
}

static NSInteger crf_tabOrderingEnabled(id self, SEL _cmd) {
    return 1;
}

static BOOL crf_returnYES(id self, SEL _cmd) {
    return YES;
}

static BOOL crf_returnNO(id self, SEL _cmd) {
    return NO;
}

// MARK: - Start Instantly on Messages Tab (Using Exact Surface From Pruned _tabBarSurfaces)

static IMP orig_tabBarViewDidAppear = NULL;
static BOOL gDidAutoOpenMessages = NO;

static void crf_tabBarViewDidAppear(id self, SEL _cmd, BOOL animated) {
    crf_pruneTabBarControllerSurfacesIvar(self);
    void (*origFn)(id, SEL, BOOL) = (void (*)(id, SEL, BOOL))orig_tabBarViewDidAppear;
    if (origFn) origFn(self, _cmd, animated);

    if (!gDidAutoOpenMessages &&
        !crf_boolPref(kCRFMergedStoriesMsgsKey) &&
        crf_boolPref(kCRFShowMessagesTabKey) &&
        crf_boolPref(kCRFStartOnMessagesKey)) {
        gDidAutoOpenMessages = YES;
        dispatch_async(dispatch_get_main_queue(), ^{
            @try {
                crf_pruneTabBarControllerSurfacesIvar(self);
                Ivar iv = class_getInstanceVariable([self class], "_tabBarSurfaces");
                NSArray *surfaces = iv ? object_getIvar(self, iv) : nil;
                id targetDirectSurface = nil;
                if ([surfaces isKindOfClass:[NSArray class]]) {
                    Class intentCls = objc_getClass("IGMainAppSurfaceIntent");
                    id canonicalDirect = nil;
                    SEL dSel = NSSelectorFromString(@"directInboxWithEntryPoint:shouldScrollToTop:selectedFilter:selectedFolder:");
                    if (intentCls && [intentCls respondsToSelector:dSel]) {
                        canonicalDirect = ((id (*)(id, SEL, id, BOOL, id, id))objc_msgSend)(intentCls, dSel, nil, NO, nil, nil);
                    }
                    for (id s in surfaces) {
                        NSString *desc = [[s description] lowercaseString];
                        if ((canonicalDirect && [s isEqual:canonicalDirect]) ||
                            (desc && [desc containsString:@"directinbox"])) {
                            targetDirectSurface = s;
                            break;
                        }
                    }
                }
                SEL selectSel = NSSelectorFromString(@"setSelectedTabBarSurface:animated:");
                if (targetDirectSurface && [self respondsToSelector:selectSel]) {
                    ((void (*)(id, SEL, id, BOOL))objc_msgSend)(self, selectSel, targetDirectSurface, NO);
                }
            } @catch (__unused NSException *ex) {
            }
        });
    }
}

// MARK: - Hide Top Create Button (and Hide Top Messages Button in Merged Mode) on IGMainAppHeaderView

static BOOL crf_isCreateSurfaceIntent(id obj) {
    if (!obj) return NO;
    Class intentCls = objc_getClass("IGMainAppSurfaceIntent");
    if (intentCls) {
        SEL postSel = NSSelectorFromString(@"posting");
        if ([intentCls respondsToSelector:postSel]) {
            id postingIntent = ((id (*)(id, SEL))objc_msgSend)(intentCls, postSel);
            if (postingIntent && [obj isEqual:postingIntent]) return YES;
        }
    }
    NSString *d = [[obj description] lowercaseString];
    return d && ([d containsString:@"posting"] || [d containsString:@"creation"] || [d containsString:@"camera"]);
}

static BOOL crf_isDirectSurfaceIntent(id obj) {
    if (!obj) return NO;
    Class intentCls = objc_getClass("IGMainAppSurfaceIntent");
    if (intentCls) {
        SEL dSel = NSSelectorFromString(@"directInboxWithEntryPoint:shouldScrollToTop:selectedFilter:selectedFolder:");
        if ([intentCls respondsToSelector:dSel]) {
            id directIntent = ((id (*)(id, SEL, id, BOOL, id, id))objc_msgSend)(intentCls, dSel, nil, NO, nil, nil);
            if (directIntent && [obj isEqual:directIntent]) return YES;
        }
    }
    NSString *d = [[obj description] lowercaseString];
    return d && ([d containsString:@"directinbox"] || [d containsString:@"direct_inbox"] || [d containsString:@"direct"]);
}

static BOOL crf_shouldDropHeaderSurfaceIntent(id obj) {
    if (!obj) return NO;
    if (crf_boolPref(kCRFHideTopCreateKey) && crf_isCreateSurfaceIntent(obj)) return YES;
    if (crf_boolPref(kCRFMergedStoriesMsgsKey) && crf_isDirectSurfaceIntent(obj)) return YES;
    return NO;
}

static BOOL crf_shouldDropHeaderControl(UIView *view) {
    if (![view isKindOfClass:[UIControl class]]) return NO;
    BOOL dropCreate = crf_boolPref(kCRFHideTopCreateKey);
    BOOL dropDirect = crf_boolPref(kCRFMergedStoriesMsgsKey);
    if (!dropCreate && !dropDirect) return NO;

    UIControl *ctrl = (UIControl *)view;
    NSSet *targets = [ctrl allTargets];
    for (id t in targets) {
        for (NSNumber *evt in @[@(UIControlEventTouchUpInside), @(UIControlEventTouchDown)]) {
            NSArray<NSString *> *actions = [ctrl actionsForTarget:t forControlEvent:evt.unsignedIntegerValue];
            for (NSString *act in actions) {
                NSString *low = [act lowercaseString];
                if (dropCreate && ([low containsString:@"createbutton"] ||
                                   [low containsString:@"didtapcreate"] ||
                                   [low containsString:@"didtapcamera"])) {
                    return YES;
                }
                if (dropDirect && ([low containsString:@"directbutton"] ||
                                   [low containsString:@"didtapdirect"])) {
                    return YES;
                }
            }
        }
    }
    return NO;
}

static IMP orig_mainHeaderInit = NULL;
static IMP orig_mainHeaderVisibleButtons = NULL;
static IMP orig_mainHeaderLayoutSubviews = NULL;

static id crf_mainHeaderInit(id self, SEL _cmd, CGRect frame, id userSession, id topRight, id secondaryRight, id tertiaryRight, id messagingStyle, NSInteger transparency) {
    if (crf_boolPref(kCRFHideTopCreateKey) || crf_boolPref(kCRFMergedStoriesMsgsKey)) {
        @try {
            NSMutableArray *kept = [NSMutableArray arrayWithCapacity:3];
            if (topRight && !crf_shouldDropHeaderSurfaceIntent(topRight)) [kept addObject:topRight];
            if (secondaryRight && !crf_shouldDropHeaderSurfaceIntent(secondaryRight)) [kept addObject:secondaryRight];
            if (tertiaryRight && !crf_shouldDropHeaderSurfaceIntent(tertiaryRight)) [kept addObject:tertiaryRight];
            topRight       = kept.count > 0 ? kept[0] : nil;
            secondaryRight = kept.count > 1 ? kept[1] : nil;
            tertiaryRight  = kept.count > 2 ? kept[2] : nil;
        } @catch (__unused NSException *ex) {
        }
    }
    id (*origFn)(id, SEL, CGRect, id, id, id, id, id, NSInteger) =
        (id (*)(id, SEL, CGRect, id, id, id, id, id, NSInteger))orig_mainHeaderInit;
    return origFn ? origFn(self, _cmd, frame, userSession, topRight, secondaryRight, tertiaryRight, messagingStyle, transparency) : nil;
}

static id crf_mainHeaderVisibleButtons(UIView *self, SEL _cmd) {
    id (*origFn)(id, SEL) = (id (*)(id, SEL))orig_mainHeaderVisibleButtons;
    id res = origFn ? origFn(self, _cmd) : nil;
    BOOL dropCreate = crf_boolPref(kCRFHideTopCreateKey);
    BOOL dropDirect = crf_boolPref(kCRFMergedStoriesMsgsKey);
    if ((!dropCreate && !dropDirect) || ![res isKindOfClass:[NSArray class]]) {
        return res;
    }
    @try {
        Ivar ivCreateBtn = class_getInstanceVariable([self class], "_rightCreateButton");
        UIView *createBtn = ivCreateBtn ? object_getIvar(self, ivCreateBtn) : nil;
        Ivar ivDirectBtn = class_getInstanceVariable([self class], "_directButton");
        UIView *directBtn = ivDirectBtn ? object_getIvar(self, ivDirectBtn) : nil;

        NSMutableArray *kept = [NSMutableArray arrayWithCapacity:[(NSArray *)res count]];
        for (UIView *btn in (NSArray *)res) {
            if ((dropCreate && btn == createBtn) ||
                (dropDirect && btn == directBtn) ||
                crf_shouldDropHeaderControl(btn)) {
                btn.hidden = YES;
                btn.alpha = 0.0;
                btn.userInteractionEnabled = NO;
                continue;
            }
            [kept addObject:btn];
        }
        return [kept copy];
    } @catch (__unused NSException *ex) {
    }
    return res;
}

static void crf_mainHeaderLayoutSubviews(UIView *self, SEL _cmd) {
    BOOL dropCreate = crf_boolPref(kCRFHideTopCreateKey);
    BOOL dropDirect = crf_boolPref(kCRFMergedStoriesMsgsKey);
    if (dropCreate || dropDirect) {
        @try {
            Ivar iv1 = class_getInstanceVariable([self class], "_topRightSurfaceIntent");
            Ivar iv2 = class_getInstanceVariable([self class], "_secondaryRightSurfaceIntent");
            Ivar iv3 = class_getInstanceVariable([self class], "_tertiaryRightSurfaceIntent");

            id s1 = iv1 ? object_getIvar(self, iv1) : nil;
            id s2 = iv2 ? object_getIvar(self, iv2) : nil;
            id s3 = iv3 ? object_getIvar(self, iv3) : nil;

            NSMutableArray *kept = [NSMutableArray arrayWithCapacity:3];
            if (s1 && !crf_shouldDropHeaderSurfaceIntent(s1)) [kept addObject:s1];
            if (s2 && !crf_shouldDropHeaderSurfaceIntent(s2)) [kept addObject:s2];
            if (s3 && !crf_shouldDropHeaderSurfaceIntent(s3)) [kept addObject:s3];

            if (iv1) object_setIvar(self, iv1, kept.count > 0 ? kept[0] : nil);
            if (iv2) object_setIvar(self, iv2, kept.count > 1 ? kept[1] : nil);
            if (iv3) object_setIvar(self, iv3, kept.count > 2 ? kept[2] : nil);
        } @catch (__unused NSException *ex) {
        }
    }

    void (*origFn)(id, SEL) = (void (*)(id, SEL))orig_mainHeaderLayoutSubviews;
    if (origFn) origFn(self, _cmd);

    if (dropCreate || dropDirect) {
        @try {
            if (dropCreate) {
                Ivar ivCreateBtn = class_getInstanceVariable([self class], "_rightCreateButton");
                UIView *createBtn = ivCreateBtn ? object_getIvar(self, ivCreateBtn) : nil;
                if ([createBtn isKindOfClass:[UIView class]]) {
                    createBtn.hidden = YES;
                    createBtn.alpha = 0.0;
                    createBtn.userInteractionEnabled = NO;
                }
            }
            if (dropDirect) {
                Ivar ivDirectBtn = class_getInstanceVariable([self class], "_directButton");
                UIView *directBtn = ivDirectBtn ? object_getIvar(self, ivDirectBtn) : nil;
                if ([directBtn isKindOfClass:[UIView class]]) {
                    directBtn.hidden = YES;
                    directBtn.alpha = 0.0;
                    directBtn.userInteractionEnabled = NO;
                }
            }
            for (UIView *sub in self.subviews) {
                if (crf_shouldDropHeaderControl(sub)) {
                    sub.hidden = YES;
                    sub.alpha = 0.0;
                    sub.userInteractionEnabled = NO;
                }
            }
        } @catch (__unused NSException *ex) {
        }
    }
}

// MARK: - Stories + Messages Merged Mode (Cold-Launch Lazy Init, Divider + Notes Dropdown, & Refresh Sync)

static const void *kCRFMergedInboxVCKey      = &kCRFMergedInboxVCKey;
static const void *kCRFMergedDividerViewKey  = &kCRFMergedDividerViewKey;
static const void *kCRFMergedAcquiredFlagKey = &kCRFMergedAcquiredFlagKey;

static IMP orig_directInboxViewDidLayout   = NULL;
static IMP orig_directInboxPTRIfPossible   = NULL;
static IMP orig_scrollingContainerDidScroll = NULL;
static IMP orig_refreshCtrlStartLoading    = NULL;
static IMP orig_refreshCtrlLayoutSubviews  = NULL;
static IMP orig_refreshCtrlDidEndDragging  = NULL;
static IMP orig_mainFeedScrollToTopTab     = NULL;
static IMP orig_mainFeedStoryDidUpdate     = NULL;

static void crf_layoutMergedStoriesAndMessages(UIViewController *mainFeedVC);

// Returns YES if the given IGRefreshControl belongs to IGMainFeedViewController
static BOOL crf_isMainFeedRefreshControl(UIView *rc) {
    if (!rc) return NO;
    @try {
        Class feedCls = objc_getClass("IGMainFeedViewController");
        if (!feedCls) return NO;
        SEL delSel = @selector(delegate);
        if ([rc respondsToSelector:delSel]) {
            id del = ((id (*)(id, SEL))objc_msgSend)(rc, delSel);
            if (del && [del isKindOfClass:feedCls]) return YES;
        }
        UIView *sv = rc.superview;
        if ([sv isKindOfClass:[UIScrollView class]]) {
            id svDel = [(UIScrollView *)sv delegate];
            if (svDel && [svDel isKindOfClass:feedCls]) return YES;
        }
    } @catch (__unused NSException *ex) {
    }
    return NO;
}

static void crf_refreshStoriesSilentlyOnMainFeed(UIViewController *mainFeedVC) {
    if (!mainFeedVC) return;
    @try {
        SEL refSel = NSSelectorFromString(@"refreshFeedWithFetchReason:animated:");
        if ([mainFeedVC respondsToSelector:refSel]) {
            ((void (*)(id, SEL, NSInteger, BOOL))objc_msgSend)(mainFeedVC, refSel, 3, NO);
        }
        SEL reloadSel = NSSelectorFromString(@"reloadStoryTray");
        if ([mainFeedVC respondsToSelector:reloadSel]) {
            ((void (*)(id, SEL))objc_msgSend)(mainFeedVC, reloadSel);
        }
    } @catch (__unused NSException *ex) {
    }
}

// Suppress IGRefreshControl vertical shift & spinner on IGMainFeedViewController in Merged Mode
static void crf_refreshCtrlStartLoading(UIView *self, SEL _cmd, BOOL animated) {
    if (crf_boolPref(kCRFMergedStoriesMsgsKey) && crf_isMainFeedRefreshControl(self)) {
        self.hidden = YES;
        self.alpha = 0.0;
        self.userInteractionEnabled = NO;
        return;
    }
    void (*origFn)(id, SEL, BOOL) = (void (*)(id, SEL, BOOL))orig_refreshCtrlStartLoading;
    if (origFn) origFn(self, _cmd, animated);
}

static void crf_refreshCtrlLayoutSubviews(UIView *self, SEL _cmd) {
    void (*origFn)(id, SEL) = (void (*)(id, SEL))orig_refreshCtrlLayoutSubviews;
    if (origFn) origFn(self, _cmd);
    if (crf_boolPref(kCRFMergedStoriesMsgsKey) && crf_isMainFeedRefreshControl(self)) {
        self.hidden = YES;
        self.alpha = 0.0;
        self.userInteractionEnabled = NO;
    }
}

// When pulling down on the Messages list in Merged Mode, also refresh Stories!
static void crf_refreshCtrlDidEndDragging(UIView *self, SEL _cmd) {
    NSInteger stateBefore = 0;
    SEL stateSel = NSSelectorFromString(@"refreshState");
    if ([self respondsToSelector:stateSel]) {
        stateBefore = ((NSInteger (*)(id, SEL))objc_msgSend)(self, stateSel);
    }

    void (*origFn)(id, SEL) = (void (*)(id, SEL))orig_refreshCtrlDidEndDragging;
    if (origFn) origFn(self, _cmd);

    if (crf_boolPref(kCRFMergedStoriesMsgsKey) && [self respondsToSelector:stateSel]) {
        NSInteger stateAfter = ((NSInteger (*)(id, SEL))objc_msgSend)(self, stateSel);
        if (stateBefore == 0 && stateAfter != 0) {
            @try {
                SEL delSel = @selector(delegate);
                id del = [self respondsToSelector:delSel] ? ((id (*)(id, SEL))objc_msgSend)(self, delSel) : nil;
                if ([del isKindOfClass:[UIViewController class]]) {
                    UIViewController *parent = [(UIViewController *)del parentViewController];
                    if (parent && [NSStringFromClass([parent class]) isEqualToString:@"IGMainFeedViewController"]) {
                        crf_refreshStoriesSilentlyOnMainFeed(parent);
                    }
                }
            } @catch (__unused NSException *ex) {
            }
        }
    }
}

static void crf_directInboxPTRIfPossible(UIViewController *self, SEL _cmd) {
    void (*origFn)(id, SEL) = (void (*)(id, SEL))orig_directInboxPTRIfPossible;
    if (origFn) origFn(self, _cmd);

    if (crf_boolPref(kCRFMergedStoriesMsgsKey)) {
        UIViewController *parent = self.parentViewController;
        if (parent && [NSStringFromClass([parent class]) isEqualToString:@"IGMainFeedViewController"]) {
            crf_refreshStoriesSilentlyOnMainFeed(parent);
        }
    }
}

// Clean in-place Stories + Chats refresh when tapping the Home icon in Merged Mode (zero downward overlap!)
static void crf_mainFeedScrollToTopTab(UIViewController *self, SEL _cmd) {
    if (!crf_boolPref(kCRFMergedStoriesMsgsKey)) {
        void (*origFn)(id, SEL) = (void (*)(id, SEL))orig_mainFeedScrollToTopTab;
        if (origFn) origFn(self, _cmd);
        return;
    }

    @try {
        // 1. Scroll horizontal Stories tray back to the front
        SEL frontSel = NSSelectorFromString(@"scrollTrayToFrontAnimated:");
        if ([self respondsToSelector:frontSel]) {
            ((void (*)(id, SEL, BOOL))objc_msgSend)(self, frontSel, YES);
        }

        // 2. Refresh Stories in place without triggering _refreshControl downward inset shift
        crf_refreshStoriesSilentlyOnMainFeed(self);

        // 3. Also scroll embedded Messages list smoothly to top
        UIViewController *inboxVC = objc_getAssociatedObject(self, kCRFMergedInboxVCKey);
        SEL inboxTopSel = NSSelectorFromString(@"scrollToTopAnimated:");
        if (inboxVC && [inboxVC respondsToSelector:inboxTopSel]) {
            ((void (*)(id, SEL, BOOL))objc_msgSend)(inboxVC, inboxTopSel, YES);
        }

        // 4. Keep feedCV locked cleanly at its resting top offset
        Ivar ivFeedCV = class_getInstanceVariable([self class], "_collectionView");
        UICollectionView *feedCV = ivFeedCV ? object_getIvar(self, ivFeedCV) : nil;
        if ([feedCV isKindOfClass:[UICollectionView class]]) {
            CGFloat restingY = -feedCV.adjustedContentInset.top;
            if (fabs(feedCV.contentOffset.y - restingY) > 0.5) {
                [feedCV setContentOffset:CGPointMake(0.0, restingY) animated:NO];
            }
        }

        crf_layoutMergedStoriesAndMessages(self);
    } @catch (__unused NSException *ex) {
    }
}

static void crf_mainFeedStoryDidUpdate(UIViewController *self, SEL _cmd, id ctrl, NSInteger type, double dur, id token, id key, NSUInteger trig) {
    void (*origFn)(id, SEL, id, NSInteger, double, id, id, NSUInteger) =
        (void (*)(id, SEL, id, NSInteger, double, id, id, NSUInteger))orig_mainFeedStoryDidUpdate;
    if (origFn) origFn(self, _cmd, ctrl, type, dur, token, key, trig);

    if (crf_boolPref(kCRFMergedStoriesMsgsKey)) {
        dispatch_async(dispatch_get_main_queue(), ^{
            crf_layoutMergedStoriesAndMessages(self);
        });
    }
}

static void crf_scrollingContainerDidScroll(UIViewController *self, SEL _cmd, UIScrollView *scrollView) {
    if (crf_boolPref(kCRFMergedStoriesMsgsKey) &&
        [objc_getAssociatedObject(self, kCRFMergedAcquiredFlagKey) boolValue] &&
        [scrollView isKindOfClass:[UICollectionView class]]) {
        @try {
            UICollectionView *cv = (UICollectionView *)scrollView;
            NSInteger count = [cv numberOfItemsInSection:0];
            if (count >= 2 && cv.bounds.size.width > 0.0) {
                NSInteger tabBarIndex = (count >= 3) ? 1 : 0;
                CGFloat maxAllowedX = (CGFloat)tabBarIndex * cv.bounds.size.width;
                if (scrollView.contentOffset.x > maxAllowedX) {
                    scrollView.contentOffset = CGPointMake(maxAllowedX, scrollView.contentOffset.y);
                }
            }
        } @catch (__unused NSException *ex) {
        }
    }

    void (*origFn)(id, SEL, id) = (void (*)(id, SEL, id))orig_scrollingContainerDidScroll;
    if (origFn) origFn(self, _cmd, scrollView);
}

static void crf_directInboxViewDidLayout(UIViewController *self, SEL _cmd) {
    void (*origFn)(id, SEL) = (void (*)(id, SEL))orig_directInboxViewDidLayout;
    if (origFn) origFn(self, _cmd);

    if (!crf_boolPref(kCRFMergedStoriesMsgsKey)) return;
    UIViewController *parent = self.parentViewController;
    if (!parent || ![NSStringFromClass([parent class]) isEqualToString:@"IGMainFeedViewController"]) return;

    @try {
        Ivar ivNavHdr = class_getInstanceVariable([self class], "_navigationHeaderView");
        UIView *navHdr = ivNavHdr ? object_getIvar(self, ivNavHdr) : nil;
        if ([navHdr isKindOfClass:[UIView class]]) {
            navHdr.hidden = YES;
            navHdr.alpha = 0.0;
            navHdr.frame = CGRectZero;
        }

        Ivar ivInboxCV = class_getInstanceVariable([self class], "_collectionView");
        UICollectionView *inboxCV = ivInboxCV ? object_getIvar(self, ivInboxCV) : nil;
        if ([inboxCV isKindOfClass:[UICollectionView class]]) {
            inboxCV.frame = self.view.bounds;
            inboxCV.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
            UIEdgeInsets insets = inboxCV.contentInset;
            insets.top = 0.0;
            insets.bottom = parent.view.safeAreaInsets.bottom;
            inboxCV.contentInset = insets;
        }
    } @catch (__unused NSException *ex) {
    }
}

static UINavigationController *crf_forceInitDirectInboxOnScrollingContainer(UIViewController *containerVC) {
    if (!containerVC) return nil;
    @try {
        Ivar ivNav = class_getInstanceVariable([containerVC class], "_directInboxNavController");
        id nav = ivNav ? object_getIvar(containerVC, ivNav) : nil;
        if ([nav isKindOfClass:[UINavigationController class]] &&
            [(UINavigationController *)nav viewControllers].count > 0) {
            return (UINavigationController *)nav;
        }

        Ivar ivCV = class_getInstanceVariable([containerVC class], "_collectionView");
        UICollectionView *cv = ivCV ? object_getIvar(containerVC, ivCV) : nil;
        if ([cv isKindOfClass:[UICollectionView class]]) {
            NSInteger itemCount = 0;
            SEL numSel = @selector(collectionView:numberOfItemsInSection:);
            if ([containerVC respondsToSelector:numSel]) {
                itemCount = ((NSInteger (*)(id, SEL, id, NSInteger))objc_msgSend)(containerVC, numSel, cv, 0);
            } else {
                itemCount = [cv numberOfItemsInSection:0];
            }
            if (itemCount >= 2) {
                [cv layoutIfNeeded];
                NSIndexPath *directIdx = [NSIndexPath indexPathForItem:(itemCount - 1) inSection:0];
                UICollectionViewCell *dummyCell = [[UICollectionViewCell alloc] initWithFrame:cv.bounds];
                SEL willSel = @selector(collectionView:willDisplayCell:forItemAtIndexPath:);
                if ([containerVC respondsToSelector:willSel]) {
                    ((void (*)(id, SEL, id, id, id))objc_msgSend)(containerVC, willSel, cv, dummyCell, directIdx);
                }
            }
        }

        nav = ivNav ? object_getIvar(containerVC, ivNav) : nil;
        if ([nav isKindOfClass:[UINavigationController class]]) {
            return (UINavigationController *)nav;
        }
    } @catch (__unused NSException *ex) {
    }
    return nil;
}

static UIViewController *crf_findOrAcquireDirectInboxVC(UIViewController *mainFeedVC) {
    UIViewController *cached = objc_getAssociatedObject(mainFeedVC, kCRFMergedInboxVCKey);
    if (cached) return cached;

    UIViewController *cur = mainFeedVC.parentViewController;
    UINavigationController *directNav = nil;
    UIViewController *foundContainerVC = nil;

    while (cur) {
        NSString *clsName = NSStringFromClass([cur class]);
        if ([clsName isEqualToString:@"IGMainAppScrollingContainerViewController"]) {
            foundContainerVC = cur;
            directNav = crf_forceInitDirectInboxOnScrollingContainer(cur);
        } else if ([clsName isEqualToString:@"IGTabBarController"] && !directNav) {
            SEL navSel = NSSelectorFromString(@"directInboxNavigationController");
            if ([cur respondsToSelector:navSel]) {
                id nav = ((id (*)(id, SEL))objc_msgSend)(cur, navSel);
                if ([nav isKindOfClass:[UINavigationController class]] &&
                    [(UINavigationController *)nav viewControllers].count > 0) {
                    directNav = (UINavigationController *)nav;
                }
            }
        }
        if (directNav && directNav.viewControllers.count > 0) break;
        cur = cur.parentViewController;
    }

    UIViewController *inboxVC = directNav.viewControllers.firstObject;
    if (!inboxVC) return nil;

    if (foundContainerVC) {
        objc_setAssociatedObject(foundContainerVC, kCRFMergedAcquiredFlagKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    [inboxVC willMoveToParentViewController:nil];
    [inboxVC.view removeFromSuperview];
    [inboxVC removeFromParentViewController];

    [mainFeedVC addChildViewController:inboxVC];
    [mainFeedVC.view addSubview:inboxVC.view];
    [inboxVC didMoveToParentViewController:mainFeedVC];

    objc_setAssociatedObject(mainFeedVC, kCRFMergedInboxVCKey, inboxVC, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return inboxVC;
}

static void crf_toggleInboxNotesLive(UIViewController *mainFeedVC, CRFStoriesDividerView *divider) {
    BOOL nextCollapsed = !crf_isNotesCollapsed();
    crf_setNotesCollapsed(nextCollapsed);
    [divider refreshStateAnimated:YES];

    UIViewController *inboxVC = objc_getAssociatedObject(mainFeedVC, kCRFMergedInboxVCKey);
    if (!inboxVC) return;

    @try {
        Ivar ivDS = class_getInstanceVariable([inboxVC class], "_inboxListAdapterDataSource");
        id ds = ivDS ? object_getIvar(inboxVC, ivDS) : nil;
        SEL reloadSel = NSSelectorFromString(@"reloadList");
        if (ds && [ds respondsToSelector:reloadSel]) {
            ((void (*)(id, SEL))objc_msgSend)(ds, reloadSel);
        }

        Ivar ivAdapter = class_getInstanceVariable([inboxVC class], "_listAdapter");
        id adapter = ivAdapter ? object_getIvar(inboxVC, ivAdapter) : nil;
        SEL updSel = NSSelectorFromString(@"performUpdatesAnimated:completion:");
        if (adapter && [adapter respondsToSelector:updSel]) {
            ((void (*)(id, SEL, BOOL, id))objc_msgSend)(adapter, updSel, YES, nil);
        }
    } @catch (__unused NSException *ex) {
    }
}

static CRFStoriesDividerView *crf_findOrCreateDividerView(UIViewController *mainFeedVC) {
    CRFStoriesDividerView *divider = objc_getAssociatedObject(mainFeedVC, kCRFMergedDividerViewKey);
    if (!divider) {
        divider = [[CRFStoriesDividerView alloc] initWithFrame:CGRectZero];
        __weak UIViewController *weakFeed = mainFeedVC;
        __weak CRFStoriesDividerView *weakDiv = divider;
        divider.onToggleNotes = ^{
            UIViewController *strongFeed = weakFeed;
            CRFStoriesDividerView *strongDiv = weakDiv;
            if (strongFeed && strongDiv) {
                crf_toggleInboxNotesLive(strongFeed, strongDiv);
            }
        };
        [mainFeedVC.view addSubview:divider];
        objc_setAssociatedObject(mainFeedVC, kCRFMergedDividerViewKey, divider, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return divider;
}

static void crf_layoutMergedStoriesAndMessages(UIViewController *mainFeedVC) {
    if (!mainFeedVC || !crf_boolPref(kCRFMergedStoriesMsgsKey)) return;
    @try {
        UIViewController *inboxVC = crf_findOrAcquireDirectInboxVC(mainFeedVC);
        if (!inboxVC) return;

        // Keep IGMainFeedViewController's own _refreshControl hidden so Stories never shift down
        Ivar ivRC = class_getInstanceVariable([mainFeedVC class], "_refreshControl");
        UIView *feedRC = ivRC ? object_getIvar(mainFeedVC, ivRC) : nil;
        if ([feedRC isKindOfClass:[UIView class]]) {
            feedRC.hidden = YES;
            feedRC.alpha = 0.0;
            feedRC.userInteractionEnabled = NO;
        }

        Ivar ivFeedCV = class_getInstanceVariable([mainFeedVC class], "_collectionView");
        UICollectionView *feedCV = ivFeedCV ? object_getIvar(mainFeedVC, ivFeedCV) : nil;

        CGFloat storiesBottomY = 0.0;
        if ([feedCV isKindOfClass:[UICollectionView class]]) {
            feedCV.scrollEnabled = NO;
            CGFloat restingOffsetY = -feedCV.adjustedContentInset.top;
            if (feedCV.adjustedContentInset.top > 0.0 && fabs(feedCV.contentOffset.y - restingOffsetY) > 0.5) {
                feedCV.contentOffset = CGPointMake(0.0, restingOffsetY);
            }
            for (UICollectionViewCell *cell in feedCV.visibleCells) {
                CGRect r = [feedCV convertRect:cell.frame toView:mainFeedVC.view];
                if (CGRectGetMaxY(r) > storiesBottomY) {
                    storiesBottomY = CGRectGetMaxY(r);
                }
            }
        }
        if (storiesBottomY < 90.0) {
            storiesBottomY = mainFeedVC.view.safeAreaInsets.top + 44.0 + 108.0;
        }

        CGFloat width = mainFeedVC.view.bounds.size.width;
        BOOL hideDropdown = crf_boolPref(kCRFHideMergedNotesDropdownKey);
        CGFloat dividerHeight = hideDropdown ? 1.0 : 24.0;

        CRFStoriesDividerView *divider = crf_findOrCreateDividerView(mainFeedVC);
        CGRect desiredDivFrame = CGRectMake(0.0, storiesBottomY, width, dividerHeight);
        if (!CGRectEqualToRect(divider.frame, desiredDivFrame)) {
            divider.frame = desiredDivFrame;
        }
        [divider refreshStateAnimated:NO];

        CGFloat inboxTopY = storiesBottomY + dividerHeight;
        CGFloat inboxHeight = MAX(0.0, mainFeedVC.view.bounds.size.height - inboxTopY);
        CGRect desiredInboxFrame = CGRectMake(0.0, inboxTopY, width, inboxHeight);
        if (!CGRectEqualToRect(inboxVC.view.frame, desiredInboxFrame)) {
            inboxVC.view.frame = desiredInboxFrame;
            [inboxVC.view setNeedsLayout];
        }
        inboxVC.view.clipsToBounds = YES;

        [mainFeedVC.view bringSubviewToFront:inboxVC.view];
        [mainFeedVC.view bringSubviewToFront:divider];

        // Ensure top app header view stays above everything
        for (UIView *sub in mainFeedVC.view.subviews) {
            NSString *sc = NSStringFromClass([sub class]);
            if ([sc containsString:@"HeaderView"]) {
                [mainFeedVC.view bringSubviewToFront:sub];
            }
        }
    } @catch (__unused NSException *ex) {
    }
}

static IMP orig_mainFeedViewDidAppear = NULL;
static IMP orig_mainFeedViewDidLayout = NULL;

static void crf_mainFeedViewDidAppear(UIViewController *self, SEL _cmd, BOOL animated) {
    void (*origFn)(id, SEL, BOOL) = (void (*)(id, SEL, BOOL))orig_mainFeedViewDidAppear;
    if (origFn) origFn(self, _cmd, animated);

    if (!crf_boolPref(kCRFMergedStoriesMsgsKey) && crf_boolPref(kCRFHideFeedReelsKey)) {
        @try {
            Ivar ivAdapter = class_getInstanceVariable([self class], "_listAdapter");
            id adapter = ivAdapter ? object_getIvar(self, ivAdapter) : nil;
            SEL updSel = NSSelectorFromString(@"performUpdatesAnimated:completion:");
            if (adapter && [adapter respondsToSelector:updSel]) {
                ((void (*)(id, SEL, BOOL, id))objc_msgSend)(adapter, updSel, NO, nil);
            }
        } @catch (__unused NSException *ex) {
        }
    }

    crf_layoutMergedStoriesAndMessages(self);
    if (crf_boolPref(kCRFMergedStoriesMsgsKey)) {
        @try {
            UIViewController *inboxVC = objc_getAssociatedObject(self, kCRFMergedInboxVCKey);
            if (inboxVC) {
                Ivar ivAdapter = class_getInstanceVariable([inboxVC class], "_listAdapter");
                id adapter = ivAdapter ? object_getIvar(inboxVC, ivAdapter) : nil;
                SEL updSel = NSSelectorFromString(@"performUpdatesAnimated:completion:");
                if (adapter && [adapter respondsToSelector:updSel]) {
                    ((void (*)(id, SEL, BOOL, id))objc_msgSend)(adapter, updSel, NO, nil);
                }
            }
        } @catch (__unused NSException *ex) {
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            crf_layoutMergedStoriesAndMessages(self);
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            crf_layoutMergedStoriesAndMessages(self);
        });
    }
}

static void crf_mainFeedViewDidLayout(UIViewController *self, SEL _cmd) {
    void (*origFn)(id, SEL) = (void (*)(id, SEL))orig_mainFeedViewDidLayout;
    if (origFn) origFn(self, _cmd);
    crf_layoutMergedStoriesAndMessages(self);
}

// MARK: - DM Header Bar Button Filtering (Calls, Blend, Business Label/Flag)

static NSString *crf_barButtonFingerprint(UIBarButtonItem *item) {
    NSMutableString *fp = [NSMutableString string];
    [fp appendFormat:@"|%@", NSStringFromClass([item class])];
    if (item.target) [fp appendFormat:@"|%@", NSStringFromClass([item.target class])];
    if (item.action) [fp appendFormat:@"|%@", NSStringFromSelector(item.action)];
    if (item.accessibilityIdentifier) [fp appendFormat:@"|%@", item.accessibilityIdentifier];
    if (item.accessibilityLabel) [fp appendFormat:@"|%@", item.accessibilityLabel];
    if (item.title) [fp appendFormat:@"|%@", item.title];
    UIView *cv = item.customView;
    if (cv) {
        [fp appendFormat:@"|%@", NSStringFromClass([cv class])];
        if (cv.accessibilityIdentifier) [fp appendFormat:@"|%@", cv.accessibilityIdentifier];
        if (cv.accessibilityLabel) [fp appendFormat:@"|%@", cv.accessibilityLabel];
        if ([cv isKindOfClass:[UIControl class]]) {
            UIControl *ctrl = (UIControl *)cv;
            for (id target in ctrl.allTargets) {
                [fp appendFormat:@"|%@", NSStringFromClass([target class])];
                for (NSString *a in [ctrl actionsForTarget:target forControlEvent:UIControlEventTouchUpInside]) {
                    [fp appendFormat:@"|%@", a];
                }
            }
        }
        for (UIView *sub in cv.subviews) {
            [fp appendFormat:@"|%@", NSStringFromClass([sub class])];
            if (sub.accessibilityIdentifier) [fp appendFormat:@"|%@", sub.accessibilityIdentifier];
            if (sub.accessibilityLabel) [fp appendFormat:@"|%@", sub.accessibilityLabel];
            if ([sub isKindOfClass:[UIControl class]]) {
                UIControl *ctrl = (UIControl *)sub;
                for (id target in ctrl.allTargets) {
                    [fp appendFormat:@"|%@", NSStringFromClass([target class])];
                    for (NSString *a in [ctrl actionsForTarget:target forControlEvent:UIControlEventTouchUpInside]) {
                        [fp appendFormat:@"|%@", a];
                    }
                }
            }
        }
    }
    return [fp lowercaseString];
}

static BOOL crf_shouldDropBarButtonItem(UIBarButtonItem *item) {
    if (!item) return NO;
    BOOL hideCreate = crf_boolPref(kCRFHideTopCreateKey);
    BOOL hideCalls  = crf_boolPref(kCRFHideDMCallsKey);
    BOOL hideBlend  = crf_boolPref(kCRFHideDMBlendKey);
    BOOL hideLabel  = crf_boolPref(kCRFHideDMLabelKey);
    if (!hideCreate && !hideCalls && !hideBlend && !hideLabel) return NO;

    @try {
        if (hideCreate) {
            Class createCls = objc_getClass("IGCreationBarButtonItem");
            if (createCls && [item isKindOfClass:createCls]) return YES;
        }

        NSString *fp = crf_barButtonFingerprint(item);

        if (hideBlend && ([fp containsString:@"blend"] ||
                          [fp containsString:@"igdirectthreadblendbutton"])) {
            return YES;
        }
        if (hideCalls && ([fp containsString:@"igdirectthreadcallbuttons"] ||
                          [fp containsString:@"audiocall"] ||
                          [fp containsString:@"videocall"] ||
                          [fp containsString:@"audio call"] ||
                          [fp containsString:@"video call"] ||
                          [fp containsString:@"voice call"] ||
                          [fp containsString:@"callbutton"])) {
            return YES;
        }
        if (hideLabel && ([fp containsString:@"flagbutton"] ||
                          [fp containsString:@"didtapflagbutton"] ||
                          [fp containsString:@"didtapnavbarflagbutton"] ||
                          [fp containsString:@"threadlabelbutton"] ||
                          [fp containsString:@"labelrightbarbutton"] ||
                          [fp containsString:@"business_tag"] ||
                          [fp containsString:@"direct_thread_flag"])) {
            return YES;
        }
    } @catch (__unused NSException *ex) {
    }
    return NO;
}

static NSArray<UIBarButtonItem *> *crf_filterBarButtonItems(NSArray<UIBarButtonItem *> *items) {
    if (![items isKindOfClass:[NSArray class]] || items.count == 0) return items;
    NSMutableArray<UIBarButtonItem *> *kept = [NSMutableArray arrayWithCapacity:items.count];
    BOOL changed = NO;
    for (UIBarButtonItem *item in items) {
        if (crf_shouldDropBarButtonItem(item)) {
            changed = YES;
        } else {
            [kept addObject:item];
        }
    }
    return changed ? kept : items;
}

static IMP orig_setRightBarButtonItemsAnimated = NULL;
static IMP orig_setLeftBarButtonItemsAnimated  = NULL;

static void crf_setRightBarButtonItemsAnimated(id self, SEL _cmd, NSArray<UIBarButtonItem *> *items, BOOL animated) {
    NSArray<UIBarButtonItem *> *filtered = crf_filterBarButtonItems(items);
    void (*origFn)(id, SEL, id, BOOL) = (void (*)(id, SEL, id, BOOL))orig_setRightBarButtonItemsAnimated;
    if (origFn) origFn(self, _cmd, filtered, animated);
}

static void crf_setLeftBarButtonItemsAnimated(id self, SEL _cmd, NSArray<UIBarButtonItem *> *items, BOOL animated) {
    NSArray<UIBarButtonItem *> *filtered = crf_filterBarButtonItems(items);
    void (*origFn)(id, SEL, id, BOOL) = (void (*)(id, SEL, id, BOOL))orig_setLeftBarButtonItemsAnimated;
    if (origFn) origFn(self, _cmd, filtered, animated);
}

static IMP orig_hasAudioCall = NULL;
static IMP orig_hasVideoCall = NULL;
static IMP orig_setBlendHidden = NULL;
static IMP orig_labelRightBarButtonItem = NULL;

static BOOL crf_hasAudioCall(id self, SEL _cmd) {
    if (crf_boolPref(kCRFHideDMCallsKey)) return NO;
    return orig_hasAudioCall ? ((BOOL (*)(id, SEL))orig_hasAudioCall)(self, _cmd) : NO;
}

static BOOL crf_hasVideoCall(id self, SEL _cmd) {
    if (crf_boolPref(kCRFHideDMCallsKey)) return NO;
    return orig_hasVideoCall ? ((BOOL (*)(id, SEL))orig_hasVideoCall)(self, _cmd) : NO;
}

static void crf_setBlendHidden(id self, SEL _cmd, BOOL hidden, BOOL animated) {
    if (crf_boolPref(kCRFHideDMBlendKey)) hidden = YES;
    if (orig_setBlendHidden) ((void (*)(id, SEL, BOOL, BOOL))orig_setBlendHidden)(self, _cmd, hidden, animated);
}

static id crf_labelRightBarButtonItem(id self, SEL _cmd, id arg) {
    if (crf_boolPref(kCRFHideDMLabelKey)) return nil;
    return orig_labelRightBarButtonItem ? ((id (*)(id, SEL, id))orig_labelRightBarButtonItem)(self, _cmd, arg) : nil;
}

// MARK: - Native Regram Settings Toggles (All OFF by Default)

static IMP orig_interfaceDefaultSettings = NULL;
static IMP orig_settingsControllerWithSections = NULL;

static id crf_interfaceDefaultSettings(id self, SEL _cmd) {
    id (*origFn)(id, SEL) = (id (*)(id, SEL))orig_interfaceDefaultSettings;
    id res = origFn ? origFn(self, _cmd) : nil;
    if ([res isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *m = [res mutableCopy];
        NSArray<NSString *> *keys = @[
            kCRFHideFeedReelsKey, kCRFHideEndOfFeedKey, kCRFHideFeedSpinnerKey,
            kCRFMergedStoriesMsgsKey, kCRFHideMergedNotesDropdownKey,
            kCRFShowMessagesTabKey, kCRFStartOnMessagesKey, kCRFHideTopCreateKey,
            kCRFHideDMCallsKey, kCRFHideDMBlendKey, kCRFHideDMLabelKey
        ];
        for (NSString *k in keys) {
            if (!m[k]) m[k] = @NO;
        }
        return [m copy];
    }
    return res;
}

static void crf_addSwitchToSection(id section, Class switchCellCls, SEL findSel, SEL cellSel, SEL addCellSel, NSString *title, NSString *key) {
    id (*findFn)(id, SEL, id) = (id (*)(id, SEL, id))objc_msgSend;
    if (findFn(section, findSel, key) != nil) return;

    void (^changeBlock)(id) = ^(id sender) {
        BOOL isOn = NO;
        uintptr_t raw = (uintptr_t)sender;
        if (raw <= 1) {
            isOn = (raw != 0);
        } else if ([sender isKindOfClass:[UISwitch class]]) {
            isOn = [(UISwitch *)sender isOn];
        } else if ([sender isKindOfClass:[NSNumber class]]) {
            isOn = [(NSNumber *)sender boolValue];
        } else if ([sender respondsToSelector:@selector(switchView)]) {
            id sw = ((id (*)(id, SEL))objc_msgSend)(sender, @selector(switchView));
            if ([sw isKindOfClass:[UISwitch class]]) {
                isOn = [(UISwitch *)sw isOn];
            }
        }
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        [defaults setBool:isOn forKey:key];
        [defaults synchronize];
    };

    id (*makeCell)(id, SEL, id, id, id) = (id (*)(id, SEL, id, id, id))objc_msgSend;
    id cell = makeCell(switchCellCls, cellSel, title, key, changeBlock);
    if (cell) {
        ((void (*)(id, SEL, id))objc_msgSend)(section, addCellSel, cell);
    }
}

static id crf_settingsControllerWithSections(id self, SEL _cmd, id title, id config, id sections) {
    @try {
        if ([sections isKindOfClass:[NSArray class]]) {
            Class switchCellCls = objc_getClass("FRSSwitchCell");
            SEL findSel = NSSelectorFromString(@"findCellWithSettingsKey:");
            SEL cellSel = NSSelectorFromString(@"cellWithTitle:settingsKey:changeBlock:");
            SEL addCellSel = NSSelectorFromString(@"addCell:");

            if (switchCellCls && [switchCellCls respondsToSelector:cellSel]) {
                for (id section in (NSArray *)sections) {
                    if ([section respondsToSelector:findSel] && [section respondsToSelector:addCellSel]) {
                        id (*findFn)(id, SEL, id) = (id (*)(id, SEL, id))objc_msgSend;
                        if (findFn(section, findSel, @"rgFeedHideSuggestedReels") != nil) {
                            crf_addSwitchToSection(section, switchCellCls, findSel, cellSel, addCellSel, @"Stories + Messages Merged Mode (Relaunch)", kCRFMergedStoriesMsgsKey);
                            crf_addSwitchToSection(section, switchCellCls, findSel, cellSel, addCellSel, @"Separator Only (Hide Notes Dropdown)", kCRFHideMergedNotesDropdownKey);
                            crf_addSwitchToSection(section, switchCellCls, findSel, cellSel, addCellSel, @"Hide All Feed Reels (Strict)", kCRFHideFeedReelsKey);
                            crf_addSwitchToSection(section, switchCellCls, findSel, cellSel, addCellSel, @"Hide 'Caught Up' Banner", kCRFHideEndOfFeedKey);
                            crf_addSwitchToSection(section, switchCellCls, findSel, cellSel, addCellSel, @"Hide Empty Feed Spinner", kCRFHideFeedSpinnerKey);
                        }
                        if (findFn(section, findSel, @"rgHideTabReels") != nil) {
                            crf_addSwitchToSection(section, switchCellCls, findSel, cellSel, addCellSel, @"Messages Tab & Swipe (Relaunch)", kCRFShowMessagesTabKey);
                            crf_addSwitchToSection(section, switchCellCls, findSel, cellSel, addCellSel, @"Start on Messages Tab", kCRFStartOnMessagesKey);
                            crf_addSwitchToSection(section, switchCellCls, findSel, cellSel, addCellSel, @"Hide Top Create Button", kCRFHideTopCreateKey);
                            crf_addSwitchToSection(section, switchCellCls, findSel, cellSel, addCellSel, @"Hide DM Call Buttons", kCRFHideDMCallsKey);
                            crf_addSwitchToSection(section, switchCellCls, findSel, cellSel, addCellSel, @"Hide DM Blend Button", kCRFHideDMBlendKey);
                            crf_addSwitchToSection(section, switchCellCls, findSel, cellSel, addCellSel, @"Hide DM Label / Flag Button", kCRFHideDMLabelKey);
                        }
                    }
                }
            }
        }
    } @catch (__unused NSException *ex) {
    }

    id (*origFn)(id, SEL, id, id, id) = (id (*)(id, SEL, id, id, id))orig_settingsControllerWithSections;
    return origFn ? origFn(self, _cmd, title, config, sections) : nil;
}

// MARK: - Hook Installation

static void crf_installFeedAndViewHooksIfNeeded(void) {
    Class feedDS = objc_getClass("IGMainFeedListAdapterDataSource");
    if (feedDS && !orig_objectsForListAdapter) {
        Method m = class_getInstanceMethod(feedDS, NSSelectorFromString(@"objectsForListAdapter:"));
        if (m) orig_objectsForListAdapter = method_setImplementation(m, (IMP)crf_objectsForListAdapter);
    }

    Class inboxDS = objc_getClass("IGDirectInboxListAdapterDataSource");
    if (inboxDS && !orig_directInboxObjectsForListAdapter) {
        Method m = class_getInstanceMethod(inboxDS, NSSelectorFromString(@"objectsForListAdapter:"));
        if (m) orig_directInboxObjectsForListAdapter = method_setImplementation(m, (IMP)crf_directInboxObjectsForListAdapter);
    }

    Class feedVC = objc_getClass("IGMainFeedViewController");
    if (feedVC && !orig_mainFeedViewDidAppear) {
        Method mDid = class_getInstanceMethod(feedVC, @selector(viewDidAppear:));
        if (mDid) orig_mainFeedViewDidAppear = method_setImplementation(mDid, (IMP)crf_mainFeedViewDidAppear);
        Method mLay = class_getInstanceMethod(feedVC, @selector(viewDidLayoutSubviews));
        if (mLay) orig_mainFeedViewDidLayout = method_setImplementation(mLay, (IMP)crf_mainFeedViewDidLayout);
        Method mTop = class_getInstanceMethod(feedVC, NSSelectorFromString(@"scrollToTopOnTappedTabBar"));
        if (mTop) orig_mainFeedScrollToTopTab = method_setImplementation(mTop, (IMP)crf_mainFeedScrollToTopTab);
        SEL storyUpdSel = NSSelectorFromString(@"storyDataController:didUpdateWithRefreshType:updateDuration:storyRankToken:deliveryLoggingKey:prefetchTrigger:");
        Method mStoryUpd = class_getInstanceMethod(feedVC, storyUpdSel);
        if (mStoryUpd) orig_mainFeedStoryDidUpdate = method_setImplementation(mStoryUpd, (IMP)crf_mainFeedStoryDidUpdate);
    }

    Class rcCls = objc_getClass("IGRefreshControl");
    if (rcCls && !orig_refreshCtrlStartLoading) {
        Method mStart = class_getInstanceMethod(rcCls, NSSelectorFromString(@"startLoadingAnimated:"));
        if (mStart) orig_refreshCtrlStartLoading = method_setImplementation(mStart, (IMP)crf_refreshCtrlStartLoading);
        Method mLay = class_getInstanceMethod(rcCls, @selector(layoutSubviews));
        if (mLay) orig_refreshCtrlLayoutSubviews = method_setImplementation(mLay, (IMP)crf_refreshCtrlLayoutSubviews);
        Method mEndDrag = class_getInstanceMethod(rcCls, NSSelectorFromString(@"scrollViewDidEndDragging"));
        if (mEndDrag) orig_refreshCtrlDidEndDragging = method_setImplementation(mEndDrag, (IMP)crf_refreshCtrlDidEndDragging);
    }
}

static void crf_installEarlyHooks(void) {
    BOOL mergedMode = crf_boolPref(kCRFMergedStoriesMsgsKey);
    BOOL enableDirectTab = !mergedMode && crf_boolPref(kCRFShowMessagesTabKey);

    crf_installFeedAndViewHooksIfNeeded();

    if (enableDirectTab) {
        Class navCfgCls = objc_getClass("_TtC25IGNavShuffleConfiguration25IGNavShuffleConfiguration");
        if (navCfgCls) {
            Method mWithLS = class_getClassMethod(navCfgCls, NSSelectorFromString(@"withLauncherSet:"));
            if (mWithLS) orig_navShuffleWithLauncherSet = method_setImplementation(mWithLS, (IMP)crf_navShuffleWithLauncherSet);

            Method mTabOrd = class_getInstanceMethod(navCfgCls, NSSelectorFromString(@"tabOrdering"));
            if (mTabOrd) method_setImplementation(mTabOrd, (IMP)crf_tabOrderingEnabled);

            Method mAnyVar = class_getInstanceMethod(navCfgCls, NSSelectorFromString(@"isAnyVariantEnabled"));
            if (mAnyVar) method_setImplementation(mAnyVar, (IMP)crf_returnYES);

            Method mSwipe = class_getInstanceMethod(navCfgCls, NSSelectorFromString(@"isTabSwipingEnabled"));
            if (mSwipe) method_setImplementation(mSwipe, (IMP)crf_returnYES);

            Method mHaptics = class_getInstanceMethod(navCfgCls, NSSelectorFromString(@"areSwipeableTabHapticsEnabled"));
            if (mHaptics) method_setImplementation(mHaptics, (IMP)crf_returnYES);
        }
    }

    Class tabBarCls = objc_getClass("IGTabBarController");
    if (tabBarCls) {
        Method mButtons = class_getInstanceMethod(tabBarCls, NSSelectorFromString(@"_initializeAndConfigureBarButtonsIfNeeded"));
        if (mButtons) orig_tabBarInitBarButtons = method_setImplementation(mButtons, (IMP)crf_tabBarInitBarButtons);

        Method mVCs = class_getInstanceMethod(tabBarCls, NSSelectorFromString(@"_initializeViewControllers"));
        if (mVCs) orig_tabBarInitVCs = method_setImplementation(mVCs, (IMP)crf_tabBarInitVCs);

        Method mSetupSwipe = class_getInstanceMethod(tabBarCls, NSSelectorFromString(@"_setupTabSwipingContainerIfNeeded"));
        if (mSetupSwipe) orig_tabBarSetupSwiping = method_setImplementation(mSetupSwipe, (IMP)crf_tabBarSetupSwiping);

        Method mAllSurf = class_getInstanceMethod(tabBarCls, NSSelectorFromString(@"allTabBarSurfaces"));
        if (mAllSurf) orig_tabBarAllSurfaces = method_setImplementation(mAllSurf, (IMP)crf_tabBarAllSurfaces);

        Method mAppear = class_getInstanceMethod(tabBarCls, @selector(viewDidAppear:));
        if (mAppear) orig_tabBarViewDidAppear = method_setImplementation(mAppear, (IMP)crf_tabBarViewDidAppear);
    }

    Class swipeCoordCls = objc_getClass("IGTabBarControllerSwipeCoordinator");
    if (swipeCoordCls) {
        SEL swipeInitSel = NSSelectorFromString(@"initWithSurfaces:parentViewController:enableNestedScrollViewFix:displayMode:cardFadeMultiplier:enableHaptics:");
        Method mSwipeInit = class_getInstanceMethod(swipeCoordCls, swipeInitSel);
        if (mSwipeInit) orig_swipeCoordInit = method_setImplementation(mSwipeInit, (IMP)crf_swipeCoordInit);
    }

    Class scrollContCls = objc_getClass("IGMainAppScrollingContainerViewController");
    if (scrollContCls) {
        Method mDidScroll = class_getInstanceMethod(scrollContCls, @selector(scrollViewDidScroll:));
        if (mDidScroll) orig_scrollingContainerDidScroll = method_setImplementation(mDidScroll, (IMP)crf_scrollingContainerDidScroll);
    }

    Class mainHeaderCls = objc_getClass("IGMainAppHeaderView");
    if (mainHeaderCls) {
        SEL initSel = NSSelectorFromString(@"initWithFrame:userSession:topRightSurfaceIntent:secondaryRightSurfaceIntent:tertiaryRightSurfaceIntent:messagingStyle:transparency:");
        Method mInit = class_getInstanceMethod(mainHeaderCls, initSel);
        if (mInit) orig_mainHeaderInit = method_setImplementation(mInit, (IMP)crf_mainHeaderInit);

        Method mVis = class_getInstanceMethod(mainHeaderCls, NSSelectorFromString(@"_visibleButtons"));
        if (mVis) orig_mainHeaderVisibleButtons = method_setImplementation(mVis, (IMP)crf_mainHeaderVisibleButtons);

        Method mLay = class_getInstanceMethod(mainHeaderCls, @selector(layoutSubviews));
        if (mLay) orig_mainHeaderLayoutSubviews = method_setImplementation(mLay, (IMP)crf_mainHeaderLayoutSubviews);
    }

    Class directInboxCls = objc_getClass("IGDirectInboxViewController");
    if (directInboxCls) {
        Method mInbLay = class_getInstanceMethod(directInboxCls, @selector(viewDidLayoutSubviews));
        if (mInbLay) orig_directInboxViewDidLayout = method_setImplementation(mInbLay, (IMP)crf_directInboxViewDidLayout);

        Method mPTR = class_getInstanceMethod(directInboxCls, NSSelectorFromString(@"_pullToRefreshIfPossible"));
        if (mPTR) orig_directInboxPTRIfPossible = method_setImplementation(mPTR, (IMP)crf_directInboxPTRIfPossible);
    }

    Method mRight = class_getInstanceMethod([UINavigationItem class], @selector(setRightBarButtonItems:animated:));
    if (mRight) orig_setRightBarButtonItemsAnimated = method_setImplementation(mRight, (IMP)crf_setRightBarButtonItemsAnimated);
    Method mLeft = class_getInstanceMethod([UINavigationItem class], @selector(setLeftBarButtonItems:animated:));
    if (mLeft) orig_setLeftBarButtonItemsAnimated = method_setImplementation(mLeft, (IMP)crf_setLeftBarButtonItemsAnimated);

    Class callCoordCls = objc_getClass("IGDirectThreadCallButtonsCoordinator");
    if (callCoordCls) {
        Method mAudio = class_getInstanceMethod(callCoordCls, NSSelectorFromString(@"hasAudioCallButton"));
        if (mAudio) orig_hasAudioCall = method_setImplementation(mAudio, (IMP)crf_hasAudioCall);
        Method mVideo = class_getInstanceMethod(callCoordCls, NSSelectorFromString(@"hasVideoCallButton"));
        if (mVideo) orig_hasVideoCall = method_setImplementation(mVideo, (IMP)crf_hasVideoCall);
    }
    Class blendCtrlCls = objc_getClass("IGDirectThreadBlendButtonController");
    if (blendCtrlCls) {
        Method mBlend = class_getInstanceMethod(blendCtrlCls, NSSelectorFromString(@"setBlendButtonHidden:animated:"));
        if (mBlend) orig_setBlendHidden = method_setImplementation(mBlend, (IMP)crf_setBlendHidden);
    }

    SEL selTabOrderingDisabled = NSSelectorFromString(@"isUpdatedTabOrderingDisabledByOverride");
    SEL selPrismColors         = NSSelectorFromString(@"isPrismColorsEnabled");
    SEL selPrismAX             = NSSelectorFromString(@"isPrismAXBaseColorsEnabled");
    SEL selLabelBarBtn         = NSSelectorFromString(@"_labelRightBarButtonItem:");

    unsigned int classCount = 0;
    Class *classes = objc_copyClassList(&classCount);
    if (!classes) return;

    for (unsigned int i = 0; i < classCount; i++) {
        Class cls = classes[i];
        unsigned int mCount = 0;
        Method *methods = class_copyMethodList(cls, &mCount);
        if (methods) {
            for (unsigned int k = 0; k < mCount; k++) {
                SEL name = method_getName(methods[k]);
                if (enableDirectTab && name == selTabOrderingDisabled) {
                    method_setImplementation(methods[k], (IMP)crf_returnNO);
                } else if (name == selPrismColors || name == selPrismAX) {
                    method_setImplementation(methods[k], (IMP)crf_returnNO);
                } else if (name == selLabelBarBtn && !orig_labelRightBarButtonItem) {
                    orig_labelRightBarButtonItem = method_setImplementation(methods[k], (IMP)crf_labelRightBarButtonItem);
                }
            }
            free(methods);
        }

        Class meta = object_getClass((id)cls);
        if (meta) {
            unsigned int cmCount = 0;
            Method *cmethods = class_copyMethodList(meta, &cmCount);
            if (cmethods) {
                for (unsigned int k = 0; k < cmCount; k++) {
                    SEL name = method_getName(cmethods[k]);
                    if (name == selPrismColors || name == selPrismAX) {
                        method_setImplementation(cmethods[k], (IMP)crf_returnNO);
                    }
                }
                free(cmethods);
            }
        }
    }
    free(classes);
}

static void crf_installDeferredHooks(void) {
    crf_installFeedAndViewHooksIfNeeded();

    Class ifaceCls = objc_getClass("RGInterfaceSection");
    if (ifaceCls) {
        Method mDef = class_getInstanceMethod(ifaceCls, NSSelectorFromString(@"defaultSettings"));
        if (mDef) orig_interfaceDefaultSettings = method_setImplementation(mDef, (IMP)crf_interfaceDefaultSettings);
    }
    Class settingsCtrlCls = objc_getClass("FRSettingsController");
    if (settingsCtrlCls) {
        Method mCtrl = class_getClassMethod(settingsCtrlCls, NSSelectorFromString(@"controllerWithTitle:configuration:sections:"));
        if (mCtrl) orig_settingsControllerWithSections = method_setImplementation(mCtrl, (IMP)crf_settingsControllerWithSections);
    }
}

__attribute__((constructor))
static void crf_init(void) {
    crf_installEarlyHooks();
    dispatch_async(dispatch_get_main_queue(), ^{
        crf_installDeferredHooks();
    });
}
