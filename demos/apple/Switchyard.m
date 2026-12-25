#import <TargetConditionals.h>
#if TARGET_OS_OSX
#import <AppKit/AppKit.h>
#define View NSView
#define Controller NSViewController
#define Stack NSStackView
#define Label NSTextField
#define Control NSControl
#define Color NSColor
#define Font NSFont
#else
#import <UIKit/UIKit.h>
#define View UIView
#define Controller UIViewController
#define Stack UIStackView
#define Label UILabel
#define Control UIControl
#define Color UIColor
#define Font UIFont
#endif

#define CAML_NAME_SPACE
#include <caml/callback.h>
#include <caml/memory.h>
#include <caml/mlvalues.h>

// Copy the OCaml screen into ARC-owned values before invoking any UI methods.
// The data types and field order are defined in core/apple_screen.mli.
static id copyData(value v) {
    if (Is_long(v)) return @(Int_val(v));
    if (Tag_val(v) == String_tag) return [NSString stringWithUTF8String:String_val(v)];
    NSMutableArray *fields = [NSMutableArray array];
    for (mlsize_t i = 0; i < Wosize_val(v); ++i) [fields addObject:copyData(Field(v, i))];
    return fields;
}

enum { SYTitle, SYOptions, SYControls, SYStations, SYLinks, SYRouteDescription, SYDuration, SYCaption, SYRows };
enum { SYPicker, SYButton, SYToggle };

static NSArray *snapshot(value update, int tag, int selection) {
    CAMLparam1(update);
    CAMLlocal1(screen);
    screen = caml_callback2(update, Val_int(tag), Val_int(selection));
    NSArray *result = copyData(screen);
    // Preserve the variant tag as well as the fields of each widget.
    value groups = Field(screen, SYControls);
    for (mlsize_t i = 0; i < Wosize_val(groups); ++i) {
        value group = Field(groups, i);
        for (mlsize_t j = 0; j < Wosize_val(group); ++j)
            [result[SYControls][i][j] addObject:@(Tag_val(Field(group, j)))];
    }
    CAMLreturnT(NSArray *, result);
}

static Color *rgb(int n) {
    return [Color colorWithRed:((n >> 16) & 255) / 255.0 green:((n >> 8) & 255) / 255.0
                          blue:(n & 255) / 255.0 alpha:1];
}

// Only the network diagram is custom drawn. Points, links, route colours and
// station names come from OCaml. Text uses the platform font at display scale.
@interface Diagram : View
@property(copy) NSArray *stations, *links;
@end
@implementation Diagram
#if TARGET_OS_OSX
- (BOOL)isFlipped { return YES; }
#endif
- (CGPoint)point:(NSInteger)i {
    NSArray *station = self.stations[i];
    CGRect box = CGRectInset(self.bounds, 31, 35);
    return CGPointMake(box.origin.x + [station[1] doubleValue] * box.size.width / 100,
                       box.origin.y + [station[2] doubleValue] * box.size.height / 100);
}
- (void)drawRect:(CGRect)dirty {
#if TARGET_OS_OSX
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    Color *paper = Color.controlBackgroundColor;
#else
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    Color *paper = Color.secondarySystemGroupedBackgroundColor;
#endif
    CGContextSetFillColorWithColor(ctx, paper.CGColor);
    CGContextFillRect(ctx, self.bounds);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    for (NSArray *link in self.links) {
        CGPoint p = [self point:[link[0] integerValue]], q = [self point:[link[1] integerValue]];
        int color = [link[2] intValue];
        CGContextSetStrokeColorWithColor(ctx, (color < 0 ? Color.separatorColor : rgb(color)).CGColor);
        CGContextSetLineWidth(ctx, color < 0 ? 3 : 6);
        CGContextMoveToPoint(ctx, p.x, p.y);
        CGContextAddLineToPoint(ctx, q.x, q.y);
        CGContextStrokePath(ctx);
    }
    for (NSInteger i = 0; i < self.stations.count; ++i) {
        NSArray *station = self.stations[i];
        CGPoint p = [self point:i];
        BOOL terminal = [station[3] boolValue];
        CGFloat r = terminal ? 8 : 5;
        CGRect circle = CGRectMake(p.x - r, p.y - r, 2*r, 2*r);
        CGContextSetFillColorWithColor(ctx, Color.labelColor.CGColor);
        CGContextFillEllipseInRect(ctx, circle);
        CGContextSetFillColorWithColor(ctx, (terminal ? Color.systemYellowColor : paper).CGColor);
        CGContextFillEllipseInRect(ctx, CGRectInset(circle, 2, 2));
        NSString *name = station[0];
        CGFloat size = self.bounds.size.width < 340 ? 11 : 12;
        NSDictionary *style = @{NSFontAttributeName:terminal ? [Font boldSystemFontOfSize:size] : [Font systemFontOfSize:size],
            NSForegroundColorAttributeName:Color.labelColor, NSBackgroundColorAttributeName:paper};
        CGSize text = [name sizeWithAttributes:style];
        CGFloat y = [station[2] intValue] == 100 ? p.y + 10 : p.y - 11 - text.height;
        [name drawAtPoint:CGPointMake(round(p.x - text.width/2), round(y)) withAttributes:style];
    }
}
@end

static Stack *stack(BOOL vertical, CGFloat spacing) {
    Stack *s = [Stack new];
    s.spacing = spacing;
#if TARGET_OS_OSX
    s.orientation = vertical ? NSUserInterfaceLayoutOrientationVertical : NSUserInterfaceLayoutOrientationHorizontal;
    s.alignment = vertical ? NSLayoutAttributeLeading : NSLayoutAttributeCenterY;
    s.distribution = NSStackViewDistributionFill;
    s.detachesHiddenViews = NO;
#else
    s.axis = vertical ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    s.alignment = vertical ? UIStackViewAlignmentFill : UIStackViewAlignmentCenter;
#endif
    return s;
}

static void append(Stack *s, View *v) {
    [s addArrangedSubview:v];
#if TARGET_OS_OSX
    if (s.orientation == NSUserInterfaceLayoutOrientationVertical)
        [v.widthAnchor constraintEqualToAnchor:s.widthAnchor].active = YES;
#endif
}

static Label *label(NSString *text, CGFloat points, BOOL secondary) {
#if TARGET_OS_OSX
    Label *v = [NSTextField labelWithString:text];
    v.font = points >= 16 ? [Font boldSystemFontOfSize:points] : [Font systemFontOfSize:points];
#else
    Label *v = [UILabel new];
    v.text = text;
    v.font = [UIFont preferredFontForTextStyle:points >= 20 ? UIFontTextStyleTitle2 :
              (points <= 12 ? UIFontTextStyleCaption1 : UIFontTextStyleBody)];
    v.adjustsFontForContentSizeCategory = YES;
    v.adjustsFontSizeToFitWidth = YES;
    v.minimumScaleFactor = 0.75;
#endif
    v.textColor = secondary ? Color.secondaryLabelColor : Color.labelColor;
    return v;
}

static void stretch(View *v) {
#if TARGET_OS_OSX
    [v setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
#else
    [v setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
#endif
}

@interface ScreenController : Controller {
    value update;
}
@property(strong) NSMutableDictionary<NSNumber *, Control *> *widgets;
@property(strong) Stack *itinerary;
@property(strong) Diagram *diagram;
- (void)send:(NSInteger)tag selection:(NSInteger)selection;
- (void)smokeTest;
@end

@implementation ScreenController
- (void)dealloc {
    if (update) caml_remove_generational_global_root(&update);
}

- (void)loadView {
    const value *start = caml_named_value("switchyard_window");
    if (!start) abort();
    update = caml_callback(*start, Val_bool(!TARGET_OS_OSX));
    caml_register_generational_global_root(&update);
    NSArray *model = snapshot(update, -1, 0);
    self.title = model[SYTitle];
    self.widgets = [NSMutableDictionary dictionary];
    Stack *body = stack(YES, 16);
    body.translatesAutoresizingMaskIntoConstraints = NO;
    self.view = [View new];
#if TARGET_OS_OSX
    self.view.frame = NSMakeRect(0, 0, 580, 530);
#endif
#if TARGET_OS_OSX
    [self.view addSubview:body];
    [NSLayoutConstraint activateConstraints:@[
        [body.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [body.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [body.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:20],
        [body.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor constant:-20]]];
#else
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll];
    [scroll addSubview:body];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide, *content = scroll.contentLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [body.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-32],
        [body.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:16],
        [body.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-16],
        [body.topAnchor constraintEqualToAnchor:content.topAnchor constant:12],
        [body.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-24]]];
#endif
    for (NSArray *group in model[SYControls]) {
        Stack *row = stack(NO, 12);
        View *previousPicker = nil;
        for (NSArray *widget in group) {
            NSString *title = widget[1];
            int kind = [widget[3] intValue];
            Control *control;
#if TARGET_OS_OSX
            if (kind == SYPicker) {
                NSPopUpButton *picker = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
                [picker addItemsWithTitles:model[SYOptions]];
                picker.controlSize = NSControlSizeLarge;
                control = picker;
            } else if (kind == SYButton) {
                NSImage *icon = [NSImage imageWithSystemSymbolName:widget[2] accessibilityDescription:title];
                control = [NSButton buttonWithImage:icon target:self action:@selector(changed:)];
                control.toolTip = title;
            } else {
                control = [NSButton checkboxWithTitle:title target:self action:@selector(changed:)];
            }
            control.target = self;
            control.action = @selector(changed:);
            [control setAccessibilityLabel:title];
#else
            if (kind == SYToggle) {
                Label *caption = label(title, 14, NO);
                stretch(caption);
                append(row, caption);
                control = [UISwitch new];
                [control addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
            } else {
                UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
                button.configuration = kind == SYPicker ? UIButtonConfiguration.tintedButtonConfiguration : UIButtonConfiguration.plainButtonConfiguration;
                [button.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
                if (kind == SYPicker) button.showsMenuAsPrimaryAction = YES;
                else {
                    [button setImage:[UIImage systemImageNamed:widget[2]] forState:UIControlStateNormal];
                    [button addTarget:self action:@selector(changed:) forControlEvents:UIControlEventTouchUpInside];
                }
                control = button;
            }
            control.accessibilityLabel = title;
#endif
            control.tag = [widget[0] integerValue];
            self.widgets[widget[0]] = control;
            if (kind == SYPicker) {
                Stack *column = stack(YES, 4);
                append(column, label(title, 12, YES));
                append(column, control);
                stretch(control);
                stretch(column);
                append(row, column);
                if (previousPicker) [column.widthAnchor constraintEqualToAnchor:previousPicker.widthAnchor].active = YES;
                previousPicker = column;
            } else append(row, control);
        }
        append(body, row);
    }
    self.diagram = [Diagram new];
    append(body, self.diagram);
#if TARGET_OS_OSX
    [self.diagram.heightAnchor constraintGreaterThanOrEqualToConstant:160].active = YES;
    [self.diagram setAccessibilityElement:YES];
    [self.diagram setAccessibilityRole:NSAccessibilityImageRole];
#else
    [self.diagram.heightAnchor constraintEqualToConstant:200].active = YES;
    self.diagram.isAccessibilityElement = YES;
    self.diagram.accessibilityTraits = UIAccessibilityTraitImage;
#endif
    self.itinerary = stack(YES, 12);
    append(body, self.itinerary);
    [self presentScreen:model];
}

- (void)changed:(Control *)sender {
#if TARGET_OS_OSX
    NSInteger selected = [sender isKindOfClass:NSPopUpButton.class] ?
        [(NSPopUpButton *)sender indexOfSelectedItem] : [(NSButton *)sender state];
#else
    NSInteger selected = [sender isKindOfClass:UISwitch.class] && [(UISwitch *)sender isOn];
#endif
    [self send:sender.tag selection:selected];
}

- (void)send:(NSInteger)tag selection:(NSInteger)selection {
    [self presentScreen:snapshot(update, (int)tag, (int)selection)];
}

- (void)presentScreen:(NSArray *)model {
    for (NSArray *group in model[SYControls]) for (NSArray *widget in group) {
        Control *control = self.widgets[widget[0]];
        if ([widget[3] intValue] == SYPicker) {
            NSInteger selected = [widget[2] integerValue];
#if TARGET_OS_OSX
            [(NSPopUpButton *)control selectItemAtIndex:selected];
#else
            UIButton *button = (UIButton *)control;
            [button setTitle:model[SYOptions][selected] forState:UIControlStateNormal];
            NSMutableArray *actions = [NSMutableArray array];
            __weak ScreenController *owner = self;
            NSInteger tag = control.tag;
            for (NSInteger i = 0; i < [model[SYOptions] count]; ++i) {
                UIAction *item = [UIAction actionWithTitle:model[SYOptions][i] image:nil identifier:nil
                    handler:^(UIAction *action) { [owner send:tag selection:i]; }];
                item.state = i == selected ? UIMenuElementStateOn : UIMenuElementStateOff;
                [actions addObject:item];
            }
            button.menu = [UIMenu menuWithTitle:widget[1] children:actions];
#endif
        } else if ([widget[3] intValue] == SYToggle) {
#if TARGET_OS_OSX
            [(NSButton *)control setState:[widget[2] boolValue] ? NSControlStateValueOn : NSControlStateValueOff];
#else
            [(UISwitch *)control setOn:[widget[2] boolValue]];
#endif
        }
    }
    self.diagram.stations = model[SYStations];
    self.diagram.links = model[SYLinks];
    [self.diagram setAccessibilityLabel:model[SYRouteDescription]];
    [self.diagram setNeedsDisplayInRect:self.diagram.bounds];
    for (View *v in self.itinerary.arrangedSubviews.copy) [v removeFromSuperview];
    Stack *header = stack(NO, 12);
    Label *duration = label(model[SYDuration], 22, NO);
    stretch(duration);
    append(header, duration);
    append(header, label(model[SYCaption], 14, YES));
    append(self.itinerary, header);
    for (NSArray *item in model[SYRows]) {
        Stack *row = stack(NO, 10);
        Label *dot = label(@"●", 14, NO);
        dot.textColor = rgb([item[0] intValue]);
        append(row, dot);
        Label *station = label(item[1], 15, NO);
        stretch(station);
        append(row, station);
        Label *line = label(item[2], 14, YES);
        [line.widthAnchor constraintEqualToConstant:96].active = YES;
        append(row, line);
        append(row, label(item[3], 14, NO));
        append(self.itinerary, row);
    }
}

- (void)smokeTest {
    if (!self.view.window || self.widgets.count != 4) abort();
    NSString *expected = @"12 min";
    for (int i = 0; i < 2; i++) {
        Stack *header = (Stack *)self.itinerary.arrangedSubviews.firstObject;
        Label *duration = (Label *)header.arrangedSubviews.firstObject;
#if TARGET_OS_OSX
        NSString *actual = duration.stringValue;
#else
        NSString *actual = duration.text;
#endif
        if (![actual isEqualToString:expected] || self.itinerary.arrangedSubviews.count != 5) abort();
        if (i == 0) {
#if TARGET_OS_OSX
            [(NSButton *)self.widgets[@3] performClick:nil];
#else
            UISwitch *toggle = (UISwitch *)self.widgets[@3];
            toggle.on = YES;
            [toggle sendActionsForControlEvents:UIControlEventValueChanged];
#endif
            expected = @"14 min";
        }
    }
#if TARGET_OS_OSX
    [(NSButton *)self.widgets[@1] performClick:nil];
    NSPopUpButton *from = (NSPopUpButton *)self.widgets[@0];
    if (![from.titleOfSelectedItem isEqualToString:@"Summit"]) abort();
    [from selectItemAtIndex:0];
    [from sendAction:from.action to:from.target];
    if (self.itinerary.arrangedSubviews.count != 1) abort();
#else
    [(UIButton *)self.widgets[@1] sendActionsForControlEvents:UIControlEventTouchUpInside];
    UIButton *from = (UIButton *)self.widgets[@0];
    if (![from.currentTitle isEqualToString:@"Summit"] || from.menu.children.count != 8) abort();
#endif
    puts("Switchyard native controls passed");
    fflush(stdout);
    exit(0);
}
@end

static void testIfRequested(ScreenController *screen) {
    if ([NSProcessInfo.processInfo.arguments containsObject:@"--smoke-test"])
        dispatch_async(dispatch_get_main_queue(), ^{ [screen smokeTest]; });
}

#if TARGET_OS_OSX
@interface AppDelegate : NSObject <NSApplicationDelegate>
@property(strong) NSWindow *window;
@end
@implementation AppDelegate
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    ScreenController *screen = [ScreenController new];
    self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 580, 530)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                  NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable
        backing:NSBackingStoreBuffered defer:NO];
    self.window.releasedWhenClosed = NO;
    self.window.contentViewController = screen;
    self.window.contentMinSize = NSMakeSize(420, 500);
    self.window.title = screen.title;
    NSMenu *bar = [NSMenu new];
    NSMenu *application = [NSMenu new];
    [bar addItemWithTitle:@"" action:NULL keyEquivalent:@""].submenu = application;
    [application addItemWithTitle:@"Hide Switchyard" action:@selector(hide:) keyEquivalent:@"h"];
    [application addItemWithTitle:@"Quit Switchyard" action:@selector(terminate:) keyEquivalent:@"q"];
    NSMenu *window = [[NSMenu alloc] initWithTitle:@"Window"];
    [bar addItemWithTitle:@"Window" action:NULL keyEquivalent:@""].submenu = window;
    [window addItemWithTitle:@"Minimize" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    [window addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"];
    NSApp.mainMenu = bar;
    NSApp.windowsMenu = window;
    [self.window center];
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    testIfRequested(screen);
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app { return YES; }
@end
#else
@interface AppDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation AppDelegate
@end
@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property(strong, nonatomic) UIWindow *window;
@end
@implementation SceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session
      options:(UISceneConnectionOptions *)options {
    ScreenController *screen = [ScreenController new];
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.rootViewController = [[UINavigationController alloc] initWithRootViewController:screen];
    [self.window makeKeyAndVisible];
    testIfRequested(screen);
}
@end
#endif

int main(int argc, char **argv) {
    @autoreleasepool {
        caml_startup(argv);
#if TARGET_OS_OSX
        NSApplication *app = NSApplication.sharedApplication;
        __attribute__((objc_precise_lifetime)) AppDelegate *delegate = [AppDelegate new];
        app.delegate = delegate;
        [app run];
        return 0;
#else
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class));
#endif
    }
}
