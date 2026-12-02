#import "DarlingLayout.h"
#import <AppKit/NSLayoutConstraint.h>
#import <AppKit/NSLayoutGuide.h>
#import <AppKit/NSStackView.h>
#import <AppKit/NSWindow.h>
#import <Foundation/NSException.h>
#include "third_party/kiwi/kiwi.h"
#include <map>
#include <cmath>
#include <set>
#include <objc/runtime.h>

// The solver gives a guide its frame; clients only read it, so the setter is not in the public header.
@interface NSLayoutGuide (DarlingLayoutFrame)
- (void)setFrame:(NSRect)frame;
@end

namespace {
// A dimension of a view whose frame the window already decides is a constant, not a variable with a required equality: the
// solver spent most of a pass adding those equalities for views that cannot move.
struct Dim {
    kiwi::Variable variable;
    bool fixed = false;
    double constant = 0;
    void fix(double value) { fixed = true; constant = value; }
    kiwi::Expression expression() const { return fixed ? kiwi::Expression(constant) : kiwi::Expression(kiwi::Term(variable)); }
    double value() const { return fixed ? constant : variable.value(); }
};
// How a view is placed: by its own frame, by its superview's size and the margins it keeps, by the constraints, or by a stack.
enum class Placement { Root, Stack, Pinned, Margins, Free };
struct Geometry {
    Dim x, y, width, height;
    Placement placement = Placement::Free;
    NSRect frame;
    CGFloat leftMargin = 0, rightMargin = 0, bottomMargin = 0, topMargin = 0;
};
class Layout {
    NSView *root;
    kiwi::Solver solver;
    // The views of the tree and the layout guides they own: an item of a constraint is either.
    std::map<id, Geometry> geometry;
    std::vector<NSLayoutGuide *> guides;
    // Items a constraint positions along x and along y: a guide that is not positioned on both keeps the frame it has.
    std::set<id> placedX, placedY;
    std::vector<NSView *> traversal;
    NSMutableArray *constraints;
    std::map<double, std::vector<kiwi::Constraint>, std::greater<double>> optional;

    // A cell view of a view-based table is laid out on its own: the table fixes its frame, so nothing inside it can move it,
    // and solving the rows' subviews together with the whole window costs far more than solving each row alone.
    std::vector<NSView *> islands;

    static bool isIsland(NSView *view) {
        static Class tableViewClass = NSClassFromString(@"NSTableView");
        return tableViewClass != Nil && [[view superview] isKindOfClass:tableViewClass] && [[view subviews] count] > 0;
    }

    void collect(NSView *view) {
        geometry.emplace(view, Geometry());
        traversal.push_back(view);
        if ([view needsLayout]) diagDirty++;
        if (view != root && isIsland(view)) {
            islands.push_back(view);
            return;
        }
        [constraints addObjectsFromArray:[view constraints]];
        for (NSLayoutGuide *guide in [view layoutGuides]) {
            geometry.emplace(guide, Geometry());
            guides.push_back(guide);
        }
        for (NSView *child in [view subviews]) collect(child);
    }

    void notePlaced(id item, NSInteger attr) {
        switch (attr) {
        case NSLayoutAttributeLeft: case NSLayoutAttributeRight: case NSLayoutAttributeLeading:
        case NSLayoutAttributeTrailing: case NSLayoutAttributeCenterX:
            placedX.insert(item); break;
        case NSLayoutAttributeTop: case NSLayoutAttributeBottom: case NSLayoutAttributeCenterY:
        case NSLayoutAttributeFirstBaseline: case NSLayoutAttributeLastBaseline:
            placedY.insert(item); break;
        default: break;
        }
    }

    kiwi::Expression attribute(id item, NSInteger attr) {
        auto found = geometry.find(item);
        if (found == geometry.end())
            [NSException raise:NSInvalidArgumentException format:@"Layout item is outside the view tree: %@", item];
        Geometry &g = found->second;
        bool isGuide = [item isKindOfClass:[NSLayoutGuide class]];
        NSView *view = isGuide ? [(NSLayoutGuide *)item owningView] : (NSView *)item;
        // Only a leading or trailing edge depends on the layout direction, and only a baseline on the text: asking a view for
        // either costs a text measurement or an appearance switch, so each is asked for when the attribute needs it.
        if (attr == NSLayoutAttributeLeading || attr == NSLayoutAttributeTrailing) {
            bool rtl = [view userInterfaceLayoutDirection] == NSUserInterfaceLayoutDirectionRightToLeft;
            if (attr == NSLayoutAttributeLeading) attr = rtl ? NSLayoutAttributeRight : NSLayoutAttributeLeft;
            else attr = rtl ? NSLayoutAttributeLeft : NSLayoutAttributeRight;
        }
        // A guide has no text: its baselines are its edges.
        auto firstOffset = [&] { return isGuide ? 0.0 : (double)[view firstBaselineOffsetFromTop]; };
        auto lastOffset = [&] { return isGuide ? 0.0 : (double)[view lastBaselineOffsetFromBottom]; };
        // Auto Layout y values increase downwards in AppKit too, so an unflipped
        // root's y is measured from its top edge.
        bool flipped = [root isFlipped];
        Geometry &rootGeom = geometry.at(root);
        auto x = [&] { return g.x.expression(); };
        auto y = [&] { return g.y.expression(); };
        auto width = [&] { return g.width.expression(); };
        auto height = [&] { return g.height.expression(); };
        auto top = [&] { return rootGeom.y.expression() + rootGeom.height.expression(); };
        switch (attr) {
        case NSLayoutAttributeLeft: return x();
        case NSLayoutAttributeRight: return x() + width();
        case NSLayoutAttributeTop: return flipped ? y() : top() - (y() + height());
        case NSLayoutAttributeBottom: return flipped ? y() + height() : top() - y();
        case NSLayoutAttributeWidth: return width();
        case NSLayoutAttributeHeight: return height();
        case NSLayoutAttributeFirstBaseline: return flipped ? y() + firstOffset() : top() - (y() + height()) + firstOffset();
        case NSLayoutAttributeLastBaseline: return flipped ? y() + height() - lastOffset() : top() - y() - lastOffset();
        case NSLayoutAttributeCenterX: return x() + width() * 0.5;
        case NSLayoutAttributeCenterY: return flipped ? y() + height() * 0.5 : top() - (y() + height() * 0.5);
        default:
            [NSException raise:NSInvalidArgumentException format:@"Unsupported layout attribute: %ld", (long)attr];
            return kiwi::Expression();
        }
    }

    // A required constraint that contradicts those already added is dropped, as AppKit breaks a constraint it cannot
    // satisfy: one bad constraint must not stop the rest of the window from being laid out.
    void add(const kiwi::Constraint &constraint, id source = nil) {
        if (constraint.strength() != kiwi::strength::required) {
            optional[constraint.strength()].push_back(constraint);
            return;
        }
        double a0=now(); nreq++;
        try { solver.addConstraint(constraint); tadd+=now()-a0; }
        catch (const kiwi::UnsatisfiableConstraint &) { tadd+=now()-a0;
            if (source) NSLog(@"Unable to simultaneously satisfy constraints, breaking %@", source);
        }
    }

    void solvePriorities() {
        for (auto &tier : optional) {
            std::vector<kiwi::Constraint> soft, frozen;
            for (const auto &constraint : tier.second) {
                soft.push_back(constraint | 1.0);
                solver.addConstraint(soft.back());
            }
            solver.updateVariables();
            for (const auto &constraint : tier.second) {
                const auto &expression = constraint.expression();
                double residual = expression.value();
                bool satisfied = kiwi::impl::nearZero(residual) ||
                    (constraint.op() == kiwi::OP_LE && residual < 0) ||
                    (constraint.op() == kiwi::OP_GE && residual > 0);
                if (satisfied)
                    frozen.push_back(constraint | kiwi::strength::required);
                else
                    frozen.push_back(expression == residual);
            }
            for (const auto &constraint : soft) solver.removeConstraint(constraint);
            for (const auto &constraint : frozen) add(constraint);
        }
        solver.updateVariables();
    }

    void intrinsic(NSView *view, Geometry &g) {
        double i0=now();
        NSSize size = [view intrinsicContentSize];
        double idt=now()-i0; tintr+=idt;
        kiwi::Variable dimensions[] = {g.width.variable, g.height.variable};
        double values[] = {size.width, size.height};
        for (int axis = 0; axis < 2; ++axis) {
            if (values[axis] == NSViewNoIntrinsicMetric) continue;
            if (!std::isfinite(values[axis]) || values[axis] < 0)
                [NSException raise:NSInvalidArgumentException format:@"Invalid intrinsic size for %@", view];
            double hugging = [view contentHuggingPriorityForOrientation:(NSLayoutConstraintOrientation)axis];
            double compression = [view contentCompressionResistancePriorityForOrientation:(NSLayoutConstraintOrientation)axis];
            add((dimensions[axis] <= values[axis]) | hugging);
            add((dimensions[axis] >= values[axis]) | compression);
        }
    }

public:
    explicit Layout(NSView *view) : root(view), constraints([[NSMutableArray alloc] init]) {}
    ~Layout() { [constraints release]; }
    double tc=0,tv=0,tk=0,ts=0,ta=0,ti=0,tadd=0,tintr=0,tconv=0; int nreq=0; int diagDirty = 0;
    static double now() { return CFAbsoluteTimeGetCurrent()*1000.0; }
    void run() {
        double t0=now();
        collect(root);
        tc=now()-t0; t0=now();
        if ([constraints count] == 0) return;
        // A superview is visited before its subviews, so what it fixes is known when a subview that follows its size is placed.
        bool rootIsContentView = [root window] != nil && [[root window] contentView] == root;
        for (NSView *view : traversal) {
            Geometry &g = geometry.at(view);
            g.frame = view == root ? [root bounds] : [view convertRect:[view bounds] toView:root];
            const NSRect frame = g.frame;
            auto pin = [&] {
                g.placement = Placement::Pinned;
                g.x.fix(frame.origin.x); g.y.fix(frame.origin.y); g.width.fix(frame.size.width); g.height.fix(frame.size.height);
            };
            if (view == root) {
                g.placement = Placement::Root;
                g.x.fix(frame.origin.x); g.y.fix(frame.origin.y);
                if (!rootIsContentView) { g.width.fix(frame.size.width); g.height.fix(frame.size.height); }
            } else if ([[view superview] isKindOfClass: NSClassFromString(@"NSStackView")]) {
                g.placement = Placement::Stack;
            } else if ([[view superview] isKindOfClass: NSClassFromString(@"NSSplitView")]) {
                // A split view (or its controller) arranges its panes itself, so a pane keeps the frame it was given
                // even when its subviews are laid out with constraints; left free it collapses to a zero size.
                pin();
            } else if ([view translatesAutoresizingMaskIntoConstraints]) {
                NSUInteger mask = [view autoresizingMask];
                auto p_found = geometry.find([view superview]);
                // Full resizing mask covers container-filling views.
                // TODO: handle partial autoresizing masks (e.g. single-axis flexible, margins)
                if (p_found != geometry.end() && (mask & (NSViewWidthSizable | NSViewHeightSizable)) == (NSViewWidthSizable | NSViewHeightSizable)) {
                    Geometry &p = p_found->second;
                    NSRect curFrame = [view frame];
                    NSView *parentView = [view superview];
                    NSRect pBounds = [parentView bounds];
                    g.placement = Placement::Margins;
                    g.leftMargin = curFrame.origin.x - pBounds.origin.x;
                    g.rightMargin = (pBounds.origin.x + pBounds.size.width) - (curFrame.origin.x + curFrame.size.width);
                    if ([parentView isFlipped]) {
                        g.topMargin = curFrame.origin.y - pBounds.origin.y;
                        g.bottomMargin = (pBounds.origin.y + pBounds.size.height) - (curFrame.origin.y + curFrame.size.height);
                    } else {
                        g.bottomMargin = curFrame.origin.y - pBounds.origin.y;
                        g.topMargin = (pBounds.origin.y + pBounds.size.height) - (curFrame.origin.y + curFrame.size.height);
                    }
                    if (p.x.fixed) g.x.fix(p.x.constant + g.leftMargin);
                    if (p.y.fixed) g.y.fix(p.y.constant + g.bottomMargin);
                    if (p.width.fixed) g.width.fix(p.width.constant - (g.leftMargin + g.rightMargin));
                    if (p.height.fixed) g.height.fix(p.height.constant - (g.bottomMargin + g.topMargin));
                } else {
                    pin();
                }
            }
        }
        for (auto &entry : geometry) {
            Geometry &g = entry.second;
            if ([entry.first isKindOfClass:[NSLayoutGuide class]]) {
                // A guide has no frame of its own to start from: only its constraints place it.
                add(g.width.variable >= 0.0); add(g.height.variable >= 0.0);
                continue;
            }
            NSView *view = entry.first;
            const NSRect frame = g.frame;
            switch (g.placement) {
            case Placement::Root:
                if (rootIsContentView) {
                    add(g.width.variable >= 0.0); add(g.height.variable >= 0.0);
                    add((g.width.variable == frame.size.width) | 500.0);
                    add((g.height.variable == frame.size.height) | 500.0);
                }
                break;
            case Placement::Stack: {
                // NSStackView arranges its subviews along its stacking axis; pin that axis strongly
                // so unconstrained stack items don't collapse, while keeping the perpendicular axis
                // weak so nib trailing/alignment constraints can still stretch or align items.
                NSStackView *stack = (NSStackView *) [view superview];
                BOOL vertical = ([stack orientation] == NSUserInterfaceLayoutOrientationVertical);
                // Keep stacking-axis pinning below NSLayoutPriorityDefaultLow (250) so non-required
                // constraints (hugging, compression resistance, explicit nib constraints) still win.
                auto stackPriority = kiwi::strength::create(0.0, 0.0, 100.0);
                auto crossPriority = kiwi::strength::weak;
                add((g.x.variable == frame.origin.x) | (vertical ? crossPriority : stackPriority));
                add((g.width.variable == frame.size.width) | (vertical ? crossPriority : stackPriority));
                add((g.y.variable == frame.origin.y) | (vertical ? stackPriority : crossPriority));
                add((g.height.variable == frame.size.height) | (vertical ? stackPriority : crossPriority));
                break;
            }
            case Placement::Margins: {
                Geometry &p = geometry.at([view superview]);
                if (!g.x.fixed) add(g.x.variable == p.x.expression() + g.leftMargin);
                if (!g.y.fixed) add(g.y.variable == p.y.expression() + g.bottomMargin);
                if (!g.width.fixed) add(g.width.variable == p.width.expression() - (g.leftMargin + g.rightMargin));
                if (!g.height.fixed) add(g.height.variable == p.height.expression() - (g.bottomMargin + g.topMargin));
                break;
            }
            case Placement::Pinned:
                break;
            case Placement::Free:
                add(g.width.variable >= 0.0); add(g.height.variable >= 0.0);
                intrinsic(view, g);
                break;
            }
        }
        tv=now()-t0; t0=now();
        for (NSLayoutConstraint *constraint in constraints) {
            // The constraints come from the views' installed lists, which -nsli_removeConstraint: empties on
            // deactivation, so each one takes part whatever -isActive answers.
            id first = [constraint firstItem], second = [constraint secondItem];
            if (![constraint isActive] &&
                (geometry.find(first) == geometry.end() || (second && geometry.find(second) == geometry.end())))
                continue;
            double priority = [constraint priority];
            if (!std::isfinite(priority) || priority <= 0 || priority > NSLayoutPriorityRequired)
                [NSException raise:NSInvalidArgumentException format:@"Invalid layout priority: %@", constraint];
            double strength = priority == NSLayoutPriorityRequired ? kiwi::strength::required : priority;
            notePlaced([constraint firstItem], [constraint firstAttribute]);
            if ([constraint secondItem]) notePlaced([constraint secondItem], [constraint secondAttribute]);
            kiwi::Expression expression = attribute([constraint firstItem], [constraint firstAttribute]);
            if ([constraint secondItem])
                expression = expression - attribute([constraint secondItem], [constraint secondAttribute]) * [constraint multiplier];
            expression = expression - [constraint constant];
            switch ([constraint relation]) {
            case NSLayoutRelationEqual: add((expression == 0.0) | strength, constraint); break;
            case NSLayoutRelationLessThanOrEqual: add((expression <= 0.0) | strength, constraint); break;
            case NSLayoutRelationGreaterThanOrEqual: add((expression >= 0.0) | strength, constraint); break;
            default: [NSException raise:NSInvalidArgumentException format:@"Invalid constraint relation: %@", constraint];
            }
        }
        tk=now()-t0; t0=now();
        solvePriorities();
        ts=now()-t0; t0=now();
        // Convert every result before changing any ancestor frame.
        NSMutableArray *views = [NSMutableArray array];
        NSMutableArray *frames = [NSMutableArray array];
        for (NSView *view : traversal) {
            if (view == root) continue;
            if ([view translatesAutoresizingMaskIntoConstraints]) {
                if ([[view superview] isKindOfClass: NSClassFromString(@"NSScrollView")] ||
                    [[view superview] isKindOfClass: NSClassFromString(@"NSClipView")])
                    continue;
                NSUInteger mask = [view autoresizingMask];
                if ((mask & (NSViewWidthSizable | NSViewHeightSizable)) != (NSViewWidthSizable | NSViewHeightSizable))
                    continue;
            }
            auto g_it = geometry.find(view);
            if (g_it == geometry.end()) continue;
            Geometry &g = g_it->second;
            NSView *parent = [view superview];
            if (!parent) continue;
            auto p_it = geometry.find(parent);
            if (p_it == geometry.end()) continue;
            Geometry &p = p_it->second;
            NSRect absolute = NSMakeRect(g.x.value(), g.y.value(), g.width.value(), g.height.value());
            NSRect relative = NSMakeRect(absolute.origin.x - p.x.value(), absolute.origin.y - p.y.value(), absolute.size.width, absolute.size.height);
            if ([parent isFlipped] != [root isFlipped])
                relative.origin.y = p.height.value() - relative.origin.y - relative.size.height;
            relative.origin.x += [parent bounds].origin.x;
            relative.origin.y += [parent bounds].origin.y;
            [views addObject:view]; [frames addObject:[NSValue valueWithRect:relative]];
        }
        // A guide's frame is in the coordinates of the view that owns it.
        std::vector<std::pair<NSLayoutGuide *, NSRect>> guideFrames;
        for (NSLayoutGuide *guide : guides) {
            if (!placedX.count(guide) || !placedY.count(guide)) continue;
            NSView *owner = [guide owningView];
            Geometry &g = geometry.at(guide), &p = geometry.at(owner);
            NSRect relative = NSMakeRect(g.x.value() - p.x.value(), g.y.value() - p.y.value(), g.width.value(), g.height.value());
            if ([owner isFlipped] != [root isFlipped])
                relative.origin.y = p.height.value() - relative.origin.y - relative.size.height;
            relative.origin.x += [owner bounds].origin.x;
            relative.origin.y += [owner bounds].origin.y;
            guideFrames.push_back({guide, relative});
        }
        if ([root window] != nil && [[root window] contentView] == root) {
            Geometry &rootG = geometry.at(root);
            NSSize solvedSize = NSMakeSize(rootG.width.value(), rootG.height.value());
            NSSize currentSize = [root bounds].size;
            if (std::abs(solvedSize.width - currentSize.width) > 0.5 ||
                std::abs(solvedSize.height - currentSize.height) > 0.5) {
                NSWindow *win = [root window];
                NSRect oldFrame = [win frame];
                NSRect oldContent = [win contentRectForFrameRect:oldFrame];
                NSRect newContent = NSMakeRect(oldContent.origin.x,
                                               NSMaxY(oldContent) - solvedSize.height,
                                               solvedSize.width,
                                               solvedSize.height);
                NSRect newWinFrame = [win frameRectForContentRect:newContent];
                resizingWindowFromLayout = true;
                @try {
                    [win setFrame:newWinFrame display:NO];
                } @finally {
                    resizingWindowFromLayout = false;
                }
            }
        }
        for (NSUInteger i = 0; i < [views count]; ++i)
            [[views objectAtIndex:i] setFrame:[[frames objectAtIndex:i] rectValue]];
        for (auto &entry : guideFrames) [entry.first setFrame:entry.second];
        ta=now()-t0; t0=now();
        for (NSView *island : islands) {
            if (![island needsLayout]) continue;
            try { Layout(island).run(); }
            catch (const std::exception &error) {
                NSLog(@"Unable to simultaneously satisfy constraints: %s", error.what());
            }
        }
        ti=now()-t0;
        double tot=tc+tv+tk+ts+ta+ti;
        if (tot > 0.3) {
            size_t nopt=0; for (auto &t : optional) nopt += t.second.size();
            NSLog(@"DIAG-LP %s views=%zu dirty=%d cons=%lu guides=%zu opt=%zu isl=%zu | collect=%.1f setup=%.1f cons=%.1f solve=%.1f apply=%.1f isl=%.1f tot=%.1f",
                  class_getName(object_getClass(root)), traversal.size(), diagDirty, (unsigned long)[constraints count], guides.size(), nopt, islands.size(), tc,tv,tk,ts,ta,ti,tot);
            NSLog(@"DIAG-LP2 nreq=%d add=%.1f intr=%.1f conv=%.1f", nreq, tadd, tintr, tconv);
        }
    }
    static bool resizingWindowFromLayout;
};
bool Layout::resizingWindowFromLayout = false;
}

void DarlingLayoutSubtree(NSView *root) {
    if (Layout::resizingWindowFromLayout) return;
    try { Layout(root).run(); }
    catch (const std::exception &error) {
        NSLog(@"Unable to simultaneously satisfy constraints: %s", error.what());
    }
}
