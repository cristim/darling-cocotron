#import "DarlingLayout.h"
#import <AppKit/NSClipView.h>
#import <AppKit/NSLayoutConstraint.h>
#import <AppKit/NSLayoutGuide.h>
#import <AppKit/NSWindow.h>
#import "NSViewLayoutInternal.h"
#import <Foundation/NSException.h>
#import <objc/runtime.h>
#include "third_party/kiwi/kiwi.h"
#include <map>
#include <set>
#include <vector>
#include <cmath>
#include <algorithm>
#include <string>
#include <functional>
#include <time.h>
#include <dlfcn.h>

// Layout guides take part as rectangles without a view. The solved frame
// is set on the guide, measured from its owning view's own origin.
@interface NSLayoutGuide (DarlingLayout)
- (void) setFrame: (NSRect) frame;
@end

static uint64_t layoutGeneration = 1;
// The generation of the latest change that was not only an invalidated intrinsic size: a pass that began
// before it has to be made again.
static uint64_t structuralGeneration = 1;
// The same for the window fits, of the changes that are in every window's view tree (DarlingLayoutInputsChanged). The
// changes in one window are kept with its content view (windowFitStructural). A change of the frame of a view the
// solver sizes is in neither.
static uint64_t fitStructuralGeneration = 1;
static NSView *viewBeingPlaced;

static void advance(uint64_t *marker, uint64_t generation) {
    uint64_t seen = __atomic_load_n(marker, __ATOMIC_RELAXED);
    while (seen < generation &&
           !__atomic_compare_exchange_n(marker, &seen, generation, false, __ATOMIC_RELAXED, __ATOMIC_RELAXED))
        ;
}

void DarlingLayoutInputsChanged(void) {
    uint64_t generation = __atomic_add_fetch(&layoutGeneration, 1, __ATOMIC_RELAXED);
    advance(&structuralGeneration, generation);
    advance(&fitStructuralGeneration, generation);
}

uint64_t DarlingLayoutFrameChanged(void) {
    return __atomic_add_fetch(&layoutGeneration, 1, __ATOMIC_RELAXED);
}

uint64_t DarlingLayoutIntrinsicSizeInvalidated(void) {
    return __atomic_add_fetch(&layoutGeneration, 1, __ATOMIC_RELAXED);
}

uint64_t DarlingLayoutGeneration(void) {
    return __atomic_load_n(&layoutGeneration, __ATOMIC_RELAXED);
}


// lspin stage only (throwaway, not for upstream): DARLING_LSPIN_TRACE=1 logs, on the main thread, every layout pass and
// window fit solve (why the solver is made again, sizes, times) and a summary every second. Default off.
static bool lspinOn() {
    static int on = -1;
    if (on < 0) on = getenv("DARLING_LSPIN_TRACE") != NULL;
    return on && [NSThread isMainThread];
}
static double lspinNow() {
    if (!lspinOn()) return 0;
    struct timespec ts; clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1e6 + ts.tv_nsec / 1e3;
}
// Counters are plain statics of trivial types (a global with a destructor needs __cxa_atexit, which AppKit does not bind).
static uint64_t lspinSolves, lspinScratch, lspinTiersOnly, lspinUnchangedSolves, lspinRemovals, lspinLines, lspinCalls, lspinTemporary;
static double lspinTierAddUs, lspinTierUpdateUs, lspinTierRemoveUs, lspinTierRefreezeUs, lspinBuildUs, lspinSolveUs, lspinApplyUs, lspinMaxSolveUs, lspinStartUs, lspinLastSummaryUs;
static uint64_t lspinSumRequired, lspinSumSoft, lspinSumViews;
static std::map<std::string, std::pair<uint64_t, double>> *lspinEventsPointer;
void DarlingLayoutTraceEvent(const char *event, id object, void *caller, double microseconds) {
    if (!lspinOn()) return;
    char key[200];
    Dl_info info;
    long offset = caller && dladdr(caller, &info) ? (long)((char *)caller - (char *)info.dli_fbase) : 0;
    snprintf(key, sizeof key, "%s %s +0x%lx", event, object ? class_getName(object_getClass(object)) : "-", offset);
    if (!lspinEventsPointer) lspinEventsPointer = new std::map<std::string, std::pair<uint64_t, double>>();
    auto &entry = (*lspinEventsPointer)[key];
    entry.first++;
    entry.second += microseconds;
}
// Frames that changed by less than 0.01 in every component, as they are set (the first 150).
void DarlingLayoutTraceFrame(NSView *view, NSRect before, NSRect after, BOOL inLayout) {
    static int logged;
    if (!lspinOn() || logged >= 150) return;
    double d = std::max(std::max(fabs(before.origin.x - after.origin.x), fabs(before.origin.y - after.origin.y)),
                        std::max(fabs(before.size.width - after.size.width), fabs(before.size.height - after.size.height)));
    if (d >= 0.01) return;
    ++logged;
    NSLog(@"LSPIN jitter %s inLayout=%d placing=%d before=%.17g,%.17g,%.17g,%.17g after=%.17g,%.17g,%.17g,%.17g", class_getName(object_getClass(view)), inLayout,
          (int)DarlingLayoutIsPlacing(view), before.origin.x, before.origin.y, before.size.width, before.size.height, after.origin.x, after.origin.y,
          after.size.width, after.size.height);
}
static void lspinSummary(double now) {
    if (lspinLastSummaryUs == 0) { lspinLastSummaryUs = now; if (lspinStartUs == 0) lspinStartUs = now; return; }
    if (now - lspinLastSummaryUs < 1e6) return;
    NSLog(@"LSPIN summary t=%.1fs window=%.2fs calls=%llu temporaryEngines=%llu solves=%llu scratch=%llu tiersOnly=%llu unchanged=%llu "
          "removeConstraint=%llu tierAdd_us=%.0f tierUpdate_us=%.0f tierRemove_us=%.0f tierRefreeze_us=%.0f build_us=%.0f solve_us=%.0f apply_us=%.0f maxSolve_us=%.0f avgViews=%.0f avgRequired=%.0f avgSoft=%.0f",
          (now - lspinStartUs) / 1e6, (now - lspinLastSummaryUs) / 1e6, (unsigned long long)lspinCalls, (unsigned long long)lspinTemporary,
          (unsigned long long)lspinSolves, (unsigned long long)lspinScratch, (unsigned long long)lspinTiersOnly,
          (unsigned long long)lspinUnchangedSolves, (unsigned long long)lspinRemovals, lspinTierAddUs, lspinTierUpdateUs, lspinTierRemoveUs, lspinTierRefreezeUs, lspinBuildUs, lspinSolveUs, lspinApplyUs,
          lspinMaxSolveUs, lspinSolves ? (double)lspinSumViews / lspinSolves : 0, lspinSolves ? (double)lspinSumRequired / lspinSolves : 0,
          lspinSolves ? (double)lspinSumSoft / lspinSolves : 0);
    lspinCalls = lspinTemporary = lspinSolves = lspinScratch = lspinTiersOnly = lspinUnchangedSolves = lspinRemovals = 0;
    lspinTierAddUs = lspinTierUpdateUs = lspinTierRemoveUs = lspinTierRefreezeUs = lspinBuildUs = lspinSolveUs = lspinApplyUs = lspinMaxSolveUs = 0;
    lspinSumRequired = lspinSumSoft = lspinSumViews = 0;
    lspinLastSummaryUs = now;
    if (lspinEventsPointer) {
        std::vector<std::pair<uint64_t, std::string>> top;
        for (auto &entry : *lspinEventsPointer) top.push_back(std::make_pair(entry.second.first, entry.first));
        std::sort(top.begin(), top.end(), [](const std::pair<uint64_t, std::string> &a, const std::pair<uint64_t, std::string> &b) { return a.first > b.first; });
        for (size_t i = 0; i < top.size() && i < 12; ++i)
            NSLog(@"LSPIN events %s n=%llu (cumulative)", top[i].second.c_str(), (unsigned long long)top[i].first);
    }
}

BOOL DarlingLayoutIsPlacing(NSView *view) {
    return viewBeingPlaced != nil && view != nil && (view == viewBeingPlaced || [view isDescendantOf:viewBeingPlaced]);
}

namespace {
// What a pass read from a view besides its frame and constraints, each only if the pass used it. A view whose
// intrinsic size was invalidated has the solver give the same result when it still answers the same.
struct ViewReads {
    bool intrinsic = false, insets = false, firstBaseline = false, lastBaseline = false;
    NSSize intrinsicSize = NSZeroSize;
    NSEdgeInsets alignmentInsets = NSEdgeInsetsMake(0, 0, 0, 0);
    CGFloat firstBaselineOffset = 0, lastBaselineOffset = 0;
    // The hugging and compression resistance priorities, by orientation, that came with the intrinsic size.
    NSLayoutPriority hugging[2] = {0, 0}, compression[2] = {0, 0};
    // The frame the layout pass left a view it sizes, and whether its origin was not solved but kept from the frame the view
    // had (no constraint mentions it): a later move of a kept origin is no input of the next pass.
    bool placed = false;
    NSRect applied = NSZeroRect;
    bool keptX = false, keptY = false;
};

struct Geometry {
    kiwi::Variable x, y, width, height;
    ViewReads reads;
};

// Identifies a required constraint from one pass to the next: the NSLayoutConstraint it stands
// for, or the item a generated constraint (frame, autoresizing, size floor) belongs to and its
// place among that item's generated constraints.
struct Key {
    void *owner;
    int ordinal;
    bool operator<(const Key &other) const {
        return owner != other.owner ? owner < other.owner : ordinal < other.ordinal;
    }
};

// The frames an application computes from floating-point results differ in their last digits from one pass to the
// next, and so does the frame a pass gives a view from the one the view had. A difference below a thousandth of a
// point (a pixel is a point or half a point) is no change: a frame that jittered by it made every pass build the
// solver again and set a frame that made the next pass needed, for as long as the application went on computing it.
const double frameTolerance = 1e-3;

bool nearlyEqual(double a, double b) { return fabs(a - b) <= frameTolerance; }

bool nearlyEqual(NSRect a, NSRect b) {
    return nearlyEqual(a.origin.x, b.origin.x) && nearlyEqual(a.origin.y, b.origin.y) &&
           nearlyEqual(a.size.width, b.size.width) && nearlyEqual(a.size.height, b.size.height);
}

// kiwi reduces expressions to one term per variable, ordered by variable, so equal constraints
// have equal term lists. A constraint made from a view's frame is the same one for a frame that is nearly the same.
bool sameConstraint(const kiwi::Constraint &a, const kiwi::Constraint &b, bool fromFrame = false) {
    if (a.op() != b.op() || a.strength() != b.strength())
        return false;
    const kiwi::Expression &first = a.expression(), &second = b.expression();
    if (first.terms().size() != second.terms().size() ||
        (fromFrame ? !nearlyEqual(first.constant(), second.constant()) : first.constant() != second.constant()))
        return false;
    for (size_t i = 0; i < first.terms().size(); ++i) {
        const kiwi::Term &one = first.terms()[i], &other = second.terms()[i];
        // The coefficients of an autoresizing constraint are shares of the sizes in the frame.
        if (!one.variable().equals(other.variable()) ||
            (fromFrame ? fabs(one.coefficient() - other.coefficient()) > 1e-6 : one.coefficient() != other.coefficient()))
            return false;
    }
    return true;
}

// Whether an optional constraint is met by the solver's current values.
bool satisfied(const kiwi::Constraint &constraint) {
    double residual = constraint.expression().value();
    return kiwi::impl::nearZero(residual) ||
        (constraint.op() == kiwi::OP_LE && residual < 0) ||
        (constraint.op() == kiwi::OP_GE && residual > 0);
}

// A constraint solver for one view's subtree that is kept from one pass to the next. Each pass
// derives all constraints from the views again and compares them with the ones the solver was
// made with.
//
// Optional constraints are met by priority: a lower priority never at the expense of a higher
// one, so each priority is solved after the one above it, with that one fixed at what it reached.
// The solver keeps those fixes, one set per priority. A pass whose required constraints and root
// size are those of the last rebuild keeps the priorities from the top down to the first one whose
// constraints changed, and solves only the ones below; a pass that changed none of them does not
// touch the solver. When the required constraints or the root size changed, the solver is made
// again, because every priority was solved on top of them.
//
// The vertical axis runs downwards from the root's top edge whatever the root's flippedness,
// so that a change of the root's height leaves the constraints of its subtree as they are.
class Engine {
public:
    enum Mode { LayoutMode, FitMode };

    explicit Engine(Mode mode) : mode(mode) {}

    bool busy = false;

    // Solves with the root held at its bounds and sets the frames of the views laid out with
    // constraints, and of layout guides.
    void layout(NSView *view) {
        Pass pass(*this, view);
        if ([constraints count] == 0) { pass.done = true; return; }
        solve();
        double applyStarted = lspinNow();
        applyResults();
        if (applyStarted) lspinApplyUs += lspinNow() - applyStarted;
        pass.done = true;
    }

    // The root's size when it is pulled towards target at the given priority instead of being
    // held at its bounds. No view is changed. Returns false when the subtree has no constraints
    // and onlyWithConstraints is set.
    bool fit(NSView *view, NSSize target, double priority, bool onlyWithConstraints, NSSize *result) {
        Pass pass(*this, view);
        if (onlyWithConstraints && [constraints count] == 0) { pass.done = true; return false; }
        this->target = target;
        targetPriority = priority;
        solve();
        Geometry &g = geometry.at(root);
        *result = NSMakeSize(g.width.value(), g.height.value());
        pass.done = true;
        return true;
    }

    const DarlingLayoutSolveCounts &solveCounts() const { return counts; }

    // -fittingSize runs on the same engine as the window fit, without recording the generation it read at.
    void forgetReads() { intrinsicSizesKnown = false; }

    // Whether the views of the subtree whose intrinsic size was invalidated after generation `since` still answer
    // what the last pass read from them (a view that pass read nothing from is no input of it).
    bool intrinsicSizesUnchanged(NSView *view, uint64_t since) {
        return intrinsicSizesKnown && !busy && unchangedSince(view, since);
    }

    enum Answer { Unseen, Same, Changed };
    // What the view's intrinsic size and the other things the last pass read from it are now, against what the pass
    // read. Unseen when the pass read no intrinsic size from it (the root of a pass, a view whose size nothing asks
    // for). Changed when it answers another thing, and also while a pass is running or when the last one did not run
    // to its end: nothing is known then.
    Answer answerOf(NSView *view) {
        auto found = geometry.find(view);
        if (found == geometry.end())
            return Unseen;
        if (!intrinsicSizesKnown || busy)
            return Changed;
        if (!found->second.reads.intrinsic)
            return Unseen;
        return readsUnchanged(view, found->second.reads) ? Same : Changed;
    }

private:
    Mode mode;
    kiwi::Solver solver;
    // The views and layout guides of the subtree, each a rectangle in the solver's coordinates.
    std::map<id, Geometry> geometry;
    // The optional constraints of one priority, and what the solver holds for them once they are solved:
    // satisfied ones as required constraints, unsatisfied ones as equalities at the residual they were left with.
    struct Soft { Key key; kiwi::Constraint constraint; };
    struct Tier { double priority; std::vector<Soft> items; std::vector<kiwi::Constraint> frozen; };
    // The solved priorities, highest first; the solver holds them on top of the last rebuild's required constraints.
    std::vector<Tier> tiers;
    bool solved = false;
    DarlingLayoutSolveCounts counts = {0, 0, 0, 0};
    // Whether the reads in the geometry are those of the last pass, which ran to its end.
    bool intrinsicSizesKnown = false;
    // The required constraints the last full rebuild had to break, and all the required constraints
    // it was given. While a pass is given the same ones the broken ones stay out of the solver and
    // the solver is kept, as a required constraint that conflicts is broken once, not again each
    // time the layout runs.
    std::map<Key, kiwi::Constraint> broken, scratchRequired;
    NSSize scratchRootSize = NSZeroSize; // the root's size then: a constraint that conflicted with it may not now

    // Per pass.
    NSView *root = nil;
    std::vector<NSView *> traversal;
    std::vector<NSLayoutGuide *> guides;
    std::set<id> seen;
    NSMutableArray *constraints = nil;
    struct Item { Key key; kiwi::Constraint constraint; NSLayoutConstraint *source; };
    std::vector<Item> required;
    std::vector<kiwi::Constraint> rootSize;
    std::map<double, std::vector<Soft>, std::greater<double>> optional;
    id generatedOwner = nil;
    int generatedOrdinal = 0;
    NSSize target = NSZeroSize;
    double targetPriority = 0;

    // Sets up and tears down one pass. A pass that ends with an exception leaves the solver in an
    // unknown state, so it is made again from scratch the next time.
    struct Pass {
        Engine &engine;
        bool done = false;
        Pass(Engine &engine, NSView *view) : engine(engine) {
            engine.busy = true;
            engine.begin(view);
        }
        ~Pass() {
            engine.intrinsicSizesKnown = done;
            if (!done)
                engine.reset();
            engine.end();
            engine.busy = false;
        }
    };

    void begin(NSView *view) {
        intrinsicSizesKnown = false;
        for (auto &entry : geometry) entry.second.reads = ViewReads();
        root = view;
        constraints = [[NSMutableArray alloc] init];
        collect(root);
        select();
    }

    void end() {
        // Items that left the subtree take nothing in the solver any more: the constraints that mention
        // them were derived from the subtree, so the next pass rebuilds the solver.
        for (auto entry = geometry.begin(); entry != geometry.end();) {
            if (seen.count(entry->first)) ++entry;
            else entry = geometry.erase(entry);
        }
        [constraints release];
        constraints = nil;
        root = nil;
        traversal.clear(); guides.clear(); seen.clear();
        required.clear(); rootSize.clear(); optional.clear();
    }

    // Whether the view still answers what the last pass read from it (nothing, if the pass did not use it).
    static bool readsUnchanged(NSView *view, const ViewReads &read) {
        if (read.intrinsic) {
            NSSize now = [view _intrinsicContentSizeForLayout];
            if (now.width != read.intrinsicSize.width || now.height != read.intrinsicSize.height)
                return false;
            // A button's default hugging priority follows its bezel and image, which are invalidated, not set.
            for (int axis = 0; axis < 2; ++axis)
                if ([view contentHuggingPriorityForOrientation:(NSLayoutConstraintOrientation)axis] != read.hugging[axis] ||
                    [view contentCompressionResistancePriorityForOrientation:(NSLayoutConstraintOrientation)axis] !=
                            read.compression[axis])
                    return false;
        }
        if (read.insets) {
            NSEdgeInsets now = [view alignmentRectInsets];
            if (now.top != read.alignmentInsets.top || now.left != read.alignmentInsets.left ||
                now.bottom != read.alignmentInsets.bottom || now.right != read.alignmentInsets.right)
                return false;
        }
        if (read.firstBaseline && [view firstBaselineOffsetFromTop] != read.firstBaselineOffset)
            return false;
        if (read.lastBaseline && [view lastBaselineOffsetFromBottom] != read.lastBaselineOffset)
            return false;
        return true;
    }

    bool unchangedSince(NSView *view, uint64_t since) {
        if ([view _intrinsicInvalidatedAt] > since) {
            auto found = geometry.find(view);
            // A view the solver does not model (select()) has nothing the pass read from it.
            bool unmodelled = found == geometry.end() && [view translatesAutoresizingMaskIntoConstraints];
            if (!unmodelled) {
                if (found == geometry.end() || !readsUnchanged(view, found->second.reads))
                    return false;
                // A frame an application sets on a view the pass sized stays until a pass is made for another reason, as far as it
                // only moves an origin that no constraint mentions: nothing depends on that origin. A new size, or an origin the
                // constraints decide, is solved or laid out by the next pass (the view's own -layout and the placing of its subviews
                // follow its size, and in an unflipped superview the height also sets where its top edge is).
                const ViewReads &read = found->second.reads;
                // A view the solver sizes that the pass did not place (it ran without constraints) is laid out again.
                bool solverSized = mode == LayoutMode && ![view translatesAutoresizingMaskIntoConstraints] && geometry.count([view superview]);
                if (solverSized && !read.placed)
                    return false;
                if (solverSized) {
                    NSRect now = [view frame];
                    if ((!read.keptX && !nearlyEqual(now.origin.x, read.applied.origin.x)) ||
                        (!read.keptY && !nearlyEqual(now.origin.y, read.applied.origin.y)) ||
                        !nearlyEqual(now.size.width, read.applied.size.width) || !nearlyEqual(now.size.height, read.applied.size.height))
                        return false;
                }
            }
        }
        for (NSView *child in [view subviews])
            if (!unchangedSince(child, since))
                return false;
        return true;
    }

    void reset() {
        solver.reset();
        tiers.clear();
        solved = false;
    }

    // Gathers the views, layout guides and constraints of the subtree; select() then keeps what the solver models.
    void collect(NSView *view) {
        traversal.push_back(view);
        [constraints addObjectsFromArray:[view constraints]];
        for (NSLayoutGuide *guide in [view layoutGuides]) guides.push_back(guide);
        for (NSView *child in [view subviews]) collect(child);
    }

    // A view that translates its autoresizing mask into constraints and that no constraint names (nor a layout guide of
    // it), with no view below it that is laid out with constraints or named, is not modelled: its frame is no input of
    // any other view's frame, and a pass never sets the frame of a view of that kind. Its autoresizing and frame constraints are
    // required constraints that follow the view's frame, so each one that was modelled made the solver be built again
    // whenever an application moved the view, and nearly every view of an application window is of that kind.
    // The views above a modelled view are modelled too, as their variables are the anchors of its constraints.
    // Test: tests/appkit-layout-unconstrained-frames-skipped.m
    void select() {
        std::set<id> inTree(traversal.begin(), traversal.end());
        std::set<id> needed;
        auto need = [&](NSView *view) {
            while (view != nil && inTree.count(view) && needed.insert(view).second)
                view = [view superview];
        };
        need(root);
        for (NSView *view : traversal)
            if (![view translatesAutoresizingMaskIntoConstraints]) need(view);
        for (NSLayoutConstraint *constraint in constraints) {
            if (![constraint isActive]) continue;
            for (id item : {[constraint firstItem], [constraint secondItem]})
                if (item != nil) need([item isKindOfClass:[NSLayoutGuide class]] ? [(NSLayoutGuide *)item owningView] : (NSView *)item);
        }
        traversal.erase(std::remove_if(traversal.begin(), traversal.end(), [&](NSView *view) { return !needed.count(view); }),
                        traversal.end());
        guides.erase(std::remove_if(guides.begin(), guides.end(), [&](NSLayoutGuide *guide) { return !needed.count([guide owningView]); }),
                     guides.end());
        for (NSView *view : traversal) { geometry.emplace(view, Geometry()); seen.insert(view); }
        for (NSLayoutGuide *guide : guides) { geometry.emplace(guide, Geometry()); seen.insert(guide); }
    }

    // Maps a rectangle in the root's coordinates to the solver's.
    NSRect solverRect(NSRect rect) const {
        if (![root isFlipped])
            rect.origin.y = NSMaxY([root bounds]) - NSMaxY(rect);
        return rect;
    }

    // The edges and sizes layout constraints refer to are those of the view's
    // alignment rectangle: the frame less the alignment insets.
    kiwi::Expression attribute(id item, NSInteger attr) {
        auto found = geometry.find(item);
        if (found == geometry.end() || !seen.count(item))
            [NSException raise:NSInvalidArgumentException format:@"Layout item is outside the view tree: %@", item];
        Geometry &g = found->second;
        bool isGuide = [item isKindOfClass:[NSLayoutGuide class]];
        NSView *view = isGuide ? [(NSLayoutGuide *)item owningView] : (NSView *)item;
        if (attr == NSLayoutAttributeLeading || attr == NSLayoutAttributeTrailing) {
            bool rtl = [view userInterfaceLayoutDirection] == NSUserInterfaceLayoutDirectionRightToLeft;
            if (attr == NSLayoutAttributeLeading)
                attr = rtl ? NSLayoutAttributeRight : NSLayoutAttributeLeft;
            else
                attr = rtl ? NSLayoutAttributeLeft : NSLayoutAttributeRight;
        }
        NSEdgeInsets insets = isGuide ? NSEdgeInsetsMake(0, 0, 0, 0) : [view alignmentRectInsets];
        if (!isGuide) {
            g.reads.insets = true;
            g.reads.alignmentInsets = insets;
        }
        // Insets name the visual sides; y runs downwards in the solver.
        kiwi::Expression left = g.x + insets.left;
        kiwi::Expression right = g.x + g.width - insets.right;
        kiwi::Expression above = g.y + insets.top;
        kiwi::Expression below = g.y + g.height - insets.bottom;
        switch (attr) {
        case NSLayoutAttributeLeft: return left;
        case NSLayoutAttributeRight: return right;
        case NSLayoutAttributeTop: return above;
        case NSLayoutAttributeBottom: return below;
        case NSLayoutAttributeWidth: return g.width - (insets.left + insets.right);
        case NSLayoutAttributeHeight: return g.height - (insets.top + insets.bottom);
        case NSLayoutAttributeCenterX: return (left + right) * 0.5;
        case NSLayoutAttributeCenterY: return (above + below) * 0.5;
        case NSLayoutAttributeFirstBaseline:
            if (isGuide) break;
            g.reads.firstBaseline = true;
            g.reads.firstBaselineOffset = [view firstBaselineOffsetFromTop];
            return above + g.reads.firstBaselineOffset;
        case NSLayoutAttributeLastBaseline:
            if (isGuide) break;
            g.reads.lastBaseline = true;
            g.reads.lastBaselineOffset = [view lastBaselineOffsetFromBottom];
            return below - g.reads.lastBaselineOffset;
        default:
            break;
        }
        [NSException raise:NSInvalidArgumentException format:@"Unsupported layout attribute: %ld", (long)attr];
        return kiwi::Expression();
    }

    // Records a constraint of the pass; an optional one has its priority as strength. `source`
    // is the constraint it stands for, nil for a generated one.
    void add(const kiwi::Constraint &constraint, NSLayoutConstraint *source = nil) {
        Key key = source ? Key{source, 0} : Key{generatedOwner, generatedOrdinal++};
        if (constraint.strength() == kiwi::strength::required) {
            required.push_back(Item{key, constraint, source});
        } else {
            optional[constraint.strength()].push_back(Soft{key, constraint});
        }
    }

    void intrinsic(NSView *view, Geometry &g) {
        NSSize size = [view _intrinsicContentSizeForLayout];
        NSEdgeInsets insets = [view alignmentRectInsets];
        g.reads.intrinsic = true;
        g.reads.intrinsicSize = size;
        for (int axis = 0; axis < 2; ++axis) {
            g.reads.hugging[axis] = [view contentHuggingPriorityForOrientation:(NSLayoutConstraintOrientation)axis];
            g.reads.compression[axis] = [view contentCompressionResistancePriorityForOrientation:(NSLayoutConstraintOrientation)axis];
        }
        g.reads.insets = true;
        g.reads.alignmentInsets = insets;
        // The intrinsic size is that of the alignment rectangle.
        kiwi::Expression dimensions[] = {g.width - (insets.left + insets.right),
                                         g.height - (insets.top + insets.bottom)};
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

    // One axis of a view whose autoresizing mask is translated into constraints. The low margin,
    // the size and the high margin of the view's frame in its superview are each either fixed or
    // flexible; flexible ones share the superview's remaining extent in proportion to their size
    // when the layout started, as the autoresizing mask documentation describes.
    void autoresizingAxis(kiwi::Variable &position, kiwi::Variable &extent, kiwi::Variable &parentPosition,
                          kiwi::Variable &parentExtent, double low, double size, double high,
                          bool lowFlexible, bool sizeFlexible, bool highFlexible) {
        kiwi::Expression comps[3] = {position - parentPosition, kiwi::Expression(extent),
                                     parentPosition + parentExtent - position - extent};
        double original[3] = {low, size, high};
        bool flexible[3] = {lowFlexible, sizeFlexible, highFlexible};
        if (!lowFlexible && !sizeFlexible && !highFlexible) {
            // Nothing flexible: the view keeps its distance from the low edge and its size.
            add(comps[0] == low);
            add(comps[1] == size);
            return;
        }
        kiwi::Expression fixedSum;
        double total = 0;
        int flexibleCount = 0;
        for (int i = 0; i < 3; ++i) {
            if (flexible[i]) { total += original[i]; ++flexibleCount; }
            else { add(comps[i] == original[i]); fixedSum = fixedSum + comps[i]; }
        }
        kiwi::Expression remaining = parentExtent - fixedSum;
        for (int i = 0; i < 3; ++i) {
            if (!flexible[i]) continue;
            double share = total > 0 ? original[i] / total : 1.0 / flexibleCount;
            add(comps[i] == remaining * share);
        }
    }

    void autoresizing(NSView *view, Geometry &g) {
        NSView *parent = [view superview];
        Geometry &p = geometry.at(parent);
        NSRect frame = [view frame];
        NSRect bounds = [parent bounds];
        NSUInteger mask = [view autoresizingMask];
        double lowX = frame.origin.x - bounds.origin.x;
        autoresizingAxis(g.x, g.width, p.x, p.width, lowX, frame.size.width, bounds.size.width - lowX - frame.size.width,
                         mask & NSViewMinXMargin, mask & NSViewWidthSizable, mask & NSViewMaxXMargin);
        double nearY = frame.origin.y - bounds.origin.y;
        double farY = bounds.size.height - nearY - frame.size.height;
        // The solver's y axis runs downwards; an unflipped superview sees its margins swapped.
        if ([parent isFlipped])
            autoresizingAxis(g.y, g.height, p.y, p.height, nearY, frame.size.height, farY,
                             mask & NSViewMinYMargin, mask & NSViewHeightSizable, mask & NSViewMaxYMargin);
        else
            autoresizingAxis(g.y, g.height, p.y, p.height, farY, frame.size.height, nearY,
                             mask & NSViewMaxYMargin, mask & NSViewHeightSizable, mask & NSViewMinYMargin);
    }

    // The Auto Layout documentation says an ambiguous layout has several valid solutions and the system picks one.
    // A variable no constraint mentions is never solved, so its view landed at the root's origin on that axis
    // (0 in the root's coordinates). That axis keeps the view's
    // position in its superview, which is what macOS 26.7.3 and 10.14.4 give (black-box observation with the test
    // below, tier 2). A group of views whose positions the constraints only tie to each other, such as a container
    // pinned to its own subviews and sized by them, has the same freedom: moving the whole group on an axis keeps
    // every constraint true, so nothing places it and it was solved at the root's origin, outside a superview that is
    // not at that origin. By inference from the observation above (not run on macOS) that group keeps its place too:
    // the first view of it in the pass's depth-first order keeps its origin and the others follow through their
    // constraints. A group is on the same footing as an unmentioned variable exactly when it can be moved freely, that
    // is when every constraint's position terms of the axis add up to zero (a position tied to a constant, or scaled,
    // does not). Sizes do not move with a group, so they are left out of the grouping.
    // Test: tests/appkit-layout-underconstrained-origin.m
    void keepUndeterminedOrigins() {
        std::set<kiwi::Variable> xs, ys;
        for (const auto &entry : geometry) {
            xs.insert(entry.second.x);
            ys.insert(entry.second.y);
        }
        std::map<kiwi::Variable, size_t> index;
        std::vector<size_t> up;
        auto find = [&](size_t i) {
            while (up[i] != i) { up[i] = up[up[i]]; i = up[i]; }
            return i;
        };
        auto node = [&](const kiwi::Variable &v) {
            auto entry = index.emplace(v, up.size());
            if (entry.second) up.push_back(entry.first->second);
            return entry.first->second;
        };
        // The positions of each axis that a constraint names are one group; a constraint that does not add up to zero over
        // them fixes the group.
        std::vector<kiwi::Variable> fixing;
        auto group = [&](const kiwi::Constraint &constraint) {
            for (const std::set<kiwi::Variable> *axis : {&xs, &ys}) {
                std::vector<kiwi::Variable> named;
                double sum = 0;
                for (const kiwi::Term &term : constraint.expression().terms())
                    if (term.coefficient() != 0 && axis->count(term.variable())) {
                        named.push_back(term.variable());
                        sum += term.coefficient();
                    }
                if (named.empty()) continue;
                size_t first = find(node(named[0]));
                for (const kiwi::Variable &v : named) {
                    size_t other = find(node(v));
                    up[other] = first;
                }
                if (std::fabs(sum) > 1e-9) fixing.push_back(named[0]);
            }
        };
        for (const Item &item : required) group(item.constraint);
        for (const auto &tier : optional)
            for (const Soft &item : tier.second) group(item.constraint);
        std::set<size_t> fixedX, fixedY, chosenX, chosenY;
        for (const kiwi::Variable &v : fixing)
            (xs.count(v) ? fixedX : fixedY).insert(find(index.at(v)));
        auto keeps = [&](const kiwi::Variable &v, const std::set<size_t> &determined, std::set<size_t> &chosen) {
            auto entry = index.find(v);
            if (entry == index.end()) return true;
            size_t group = find(entry->second);
            return !determined.count(group) && chosen.insert(group).second;
        };
        // A width or height that nothing but the view's own floor (>= 0) mentions is kept the same way, at the size of the view's
        // frame: no other view's result depends on it, and without it the pass zeroes the size an application gave such a view
        // from its own layout code, which then sets it again at every display cycle. By inference from the origin observation
        // (not run on macOS; probe P30, xcode-mac-requests item 20); tier 3.
        std::vector<kiwi::Variable> mentioned;
        auto mention = [&](const kiwi::Constraint &constraint) {
            for (const kiwi::Term &term : constraint.expression().terms())
                if (term.coefficient() != 0) mentioned.push_back(term.variable());
        };
        for (const Item &item : required) mention(item.constraint);
        for (const auto &tier : optional)
            for (const Soft &item : tier.second) mention(item.constraint);
        std::sort(mentioned.begin(), mentioned.end());
        auto mentions = [&](const kiwi::Variable &v) {
            auto range = std::equal_range(mentioned.begin(), mentioned.end(), v);
            return range.second - range.first;
        };
        for (NSView *view : traversal) {
            if (view == root || [view translatesAutoresizingMaskIntoConstraints]) continue;
            Geometry &g = geometry.at(view);
            bool keepX = keeps(g.x, fixedX, chosenX), keepY = keeps(g.y, fixedY, chosenY);
            // The floor of build() is the one mention of a size nothing else constrains.
            bool keepWidth = mentions(g.width) == 1, keepHeight = mentions(g.height) == 1;
            if (!keepX && !keepY && !keepWidth && !keepHeight) continue;
            NSView *parent = [view superview];
            Geometry &p = geometry.at(parent);
            // The inverse of applyResults: the frame less the parent's bounds origin, which a clip view does not add.
            NSPoint offset = [parent isKindOfClass:[NSClipView class]] ? NSZeroPoint : [parent bounds].origin;
            NSPoint origin = NSMakePoint([view frame].origin.x - offset.x, [view frame].origin.y - offset.y);
            generatedOwner = view;
            generatedOrdinal = 500;
            if (keepX)
                add(g.x - p.x == origin.x);
            if (keepY) {
                if ([parent isFlipped])
                    add(g.y - p.y == origin.y);
                else
                    add(p.y + p.height - g.y - g.height == origin.y);
            }
            if (keepWidth)
                add(g.width == std::max<double>(0, [view frame].size.width));
            if (keepHeight)
                add(g.height == std::max<double>(0, [view frame].size.height));
            g.reads.keptX = keepX; g.reads.keptY = keepY;
        }
        generatedOwner = nil;
    }

    void build() {
        for (NSView *view : traversal) {
            Geometry &g = geometry.at(view);
            generatedOwner = view;
            generatedOrdinal = 0;
            if (view == root) {
                if (mode == FitMode) {
                    add(g.x == 0.0); add(g.y == 0.0);
                    add(g.width >= 0.0); add(g.height >= 0.0);
                    intrinsic(view, g);
                } else {
                    NSRect bounds = [root bounds];
                    add(g.x == bounds.origin.x); add(g.y == ([root isFlipped] ? bounds.origin.y : 0.0));
                    rootSize.push_back(g.width == bounds.size.width);
                    rootSize.push_back(g.height == bounds.size.height);
                }
            } else if ([view translatesAutoresizingMaskIntoConstraints] && [view superview] &&
                       seen.count([view superview])) {
                autoresizing(view, g);
            } else if ([view translatesAutoresizingMaskIntoConstraints]) {
                NSRect frame = solverRect([view convertRect:[view bounds] toView:root]);
                add(g.x == frame.origin.x); add(g.y == frame.origin.y);
                add(g.width == frame.size.width); add(g.height == frame.size.height);
            } else {
                add(g.width >= 0.0); add(g.height >= 0.0);
                intrinsic(view, g);
            }
        }
        for (NSLayoutGuide *guide : guides) {
            Geometry &g = geometry.at(guide);
            generatedOwner = guide;
            generatedOrdinal = 0;
            add(g.width >= 0.0); add(g.height >= 0.0);
        }
        generatedOwner = nil;
        for (NSLayoutConstraint *constraint in constraints) {
            if (![constraint isActive]) continue;
            double priority = [constraint priority];
            if (!std::isfinite(priority) || priority <= 0 || priority > NSLayoutPriorityRequired)
                [NSException raise:NSInvalidArgumentException format:@"Invalid layout priority: %@", constraint];
            double strength = priority == NSLayoutPriorityRequired ? kiwi::strength::required : priority;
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
        keepUndeterminedOrigins();
        if (mode == FitMode) {
            Geometry &g = geometry.at(root);
            generatedOwner = root;
            generatedOrdinal = 1000;
            add((g.width == (double)target.width) | targetPriority);
            add((g.height == (double)target.height) | targetPriority);
        }
    }

    // lspin stage only: why the solver is made again (what differs from the last full rebuild).
    std::string lspinWhy() const {
        std::string out;
        char buf[400];
        if (!solved) return "unsolved (first pass, or reset after an exception)";
        if (required.size() != scratchRequired.size()) {
            snprintf(buf, sizeof buf, "requiredCount %zu->%zu; ", scratchRequired.size(), required.size());
            out += buf;
        }
        if (mode == LayoutMode && !NSEqualSizes([root bounds].size, scratchRootSize)) {
            snprintf(buf, sizeof buf, "rootBounds %gx%g->%gx%g; ", scratchRootSize.width, scratchRootSize.height,
                     [root bounds].size.width, [root bounds].size.height);
            out += buf;
        }
        std::set<Key> now;
        int shown = 0, added = 0, changed = 0;
        for (const Item &item : required) {
            now.insert(item.key);
            auto found = scratchRequired.find(item.key);
            bool isNew = found == scratchRequired.end();
            if (!isNew && sameConstraint(found->second, item.constraint)) continue;
            ++(isNew ? added : changed);
            if (shown++ >= 6) continue;
            id owner = (id)item.key.owner;
            if (item.source) {
                snprintf(buf, sizeof buf, "%s NSLayoutConstraint(first=%s attr%ld second=%s attr%ld rel%ld const=%g) ", isNew ? "NEW" : "CHANGED",
                         class_getName(object_getClass([item.source firstItem])), (long)[item.source firstAttribute],
                         [item.source secondItem] ? class_getName(object_getClass([item.source secondItem])) : "-",
                         (long)[item.source secondAttribute], (long)[item.source relation], [item.source constant]);
            } else {
                double old = isNew ? 0 : found->second.expression().constant();
                snprintf(buf, sizeof buf, "%s generated(owner=%s ord=%d const %.17g->%.17g) ", isNew ? "NEW" : "CHANGED",
                         class_getName(object_getClass(owner)), item.key.ordinal, old, item.constraint.expression().constant());
            }
            out += buf;
        }
        int removed = 0;
        for (const auto &entry : scratchRequired) if (!now.count(entry.first)) ++removed;
        snprintf(buf, sizeof buf, "[added=%d changed=%d removed=%d]", added, changed, removed);
        out += buf;
        return out;
    }

    // lspin stage only: the connected components of the variables, joined by every constraint of the pass.
    std::string lspinComponents() const {
        std::map<kiwi::Variable, kiwi::Variable> up;
        std::function<kiwi::Variable(const kiwi::Variable &)> find = [&](const kiwi::Variable &v) {
            auto entry = up.emplace(v, v);
            if (entry.first->second.equals(v)) return v;
            kiwi::Variable root = find(entry.first->second);
            entry.first->second = root;
            return root;
        };
        std::vector<kiwi::Constraint> all;
        for (const Item &item : required) all.push_back(item.constraint);
        for (const auto &tier : optional) for (const Soft &item : tier.second) all.push_back(item.constraint);
        for (const kiwi::Constraint &constraint : all) {
            const auto &terms = constraint.expression().terms();
            for (size_t i = 1; i < terms.size(); ++i) {
                kiwi::Variable a = find(terms[0].variable()), b = find(terms[i].variable());
                if (!a.equals(b)) up[a] = b;
            }
            if (!terms.empty()) find(terms[0].variable());
        }
        std::map<kiwi::Variable, std::pair<size_t, size_t>> sizes; // variables, constraints
        for (auto &entry : up) ++sizes[find(entry.first)].first;
        for (const kiwi::Constraint &constraint : all)
            if (!constraint.expression().terms().empty()) ++sizes[find(constraint.expression().terms()[0].variable())].second;
        std::vector<std::pair<size_t, size_t>> list;
        for (auto &entry : sizes) list.push_back(entry.second);
        std::sort(list.begin(), list.end(), [](const std::pair<size_t, size_t> &a, const std::pair<size_t, size_t> &b) { return a.second > b.second; });
        char buf[500];
        int n = snprintf(buf, sizeof buf, "components=%zu largest(vars/constraints):", list.size());
        for (size_t i = 0; i < list.size() && i < 6 && n < 450; ++i)
            n += snprintf(buf + n, sizeof buf - n, " %zu/%zu", list[i].first, list[i].second);
        return buf;
    }

    void solve() {
        double started = lspinNow();
        double addBefore = lspinTierAddUs, updateBefore = lspinTierUpdateUs, removeBefore = lspinTierRemoveUs, refreezeBefore = lspinTierRefreezeUs;
        build();
        double built = lspinNow();
        ++counts.passes;
        const char *how = "unchanged";
        std::string why;
        uint64_t unchangedBefore = counts.unchanged, tiersBefore = counts.tierSolves, removalsBefore = lspinRemovals;
        bool on = started != 0;
        if (solved && sameRequired()) {
            solveChangedTiers();
            if (counts.unchanged == unchangedBefore) how = "tiers";
        } else {
            if (on) why = lspinWhy();
            solveFromScratch();
            how = "scratch";
        }
        if (!on) return;
        double finished = lspinNow();
        size_t soft = 0;
        for (const auto &tier : optional) soft += tier.second.size();
        ++lspinSolves;
        if (how[0] == 's') ++lspinScratch; else if (how[0] == 't') ++lspinTiersOnly; else ++lspinUnchangedSolves;
        lspinBuildUs += built - started; lspinSolveUs += finished - built;
        lspinMaxSolveUs = std::max(lspinMaxSolveUs, finished - built);
        lspinSumViews += traversal.size(); lspinSumRequired += required.size(); lspinSumSoft += soft;
        if (how[0] != 'u' && (lspinLines < 700 || finished - built > 20000)) {
            ++lspinLines;
            NSLog(@"LSPIN solve %s t=%.2fs mode=%s root=%s@%p window=%s views=%zu guides=%zu vars=%zu required=%zu soft=%zu tiers=%zu tierSolves=%llu "
                  "removeConstraint=%llu build_us=%.0f solve_us=%.0f tier(add/update/remove/refreeze)_us=%.0f/%.0f/%.0f/%.0f%s%s",
                  how, (started - lspinStartUs) / 1e6, mode == LayoutMode ? "layout" : "fit", class_getName(object_getClass(root)), root,
                  [root window] ? class_getName(object_getClass([root window])) : "-", traversal.size(), guides.size(),
                  (traversal.size() + guides.size()) * 4, required.size(), soft, optional.size(),
                  (unsigned long long)(counts.tierSolves - tiersBefore), (unsigned long long)(lspinRemovals - removalsBefore),
                  built - started, finished - built, lspinTierAddUs - addBefore, lspinTierUpdateUs - updateBefore, lspinTierRemoveUs - removeBefore, lspinTierRefreezeUs - refreezeBefore, why.empty() ? "" : " why: ", why.c_str());
            if (how[0] == 's') NSLog(@"LSPIN   graph %s", lspinComponents().c_str());
        }
        lspinSummary(finished);
    }

    // Whether this pass's required constraints are those of the last full rebuild.
    bool sameRequired() const {
        if (required.size() != scratchRequired.size()) return false;
        if (mode == LayoutMode && !NSEqualSizes([root bounds].size, scratchRootSize)) return false;
        for (const Item &item : required) {
            auto found = scratchRequired.find(item.key);
            if (found == scratchRequired.end() || !sameConstraint(found->second, item.constraint, item.source == nil)) return false;
        }
        return true;
    }

    static bool sameTier(const Tier &tier, const std::pair<const double, std::vector<Soft>> &now) {
        if (tier.priority != now.first || tier.items.size() != now.second.size()) return false;
        for (size_t i = 0; i < tier.items.size(); ++i)
            if (tier.items[i].key < now.second[i].key || now.second[i].key < tier.items[i].key ||
                !sameConstraint(tier.items[i].constraint, now.second[i].constraint))
                return false;
        return true;
    }

    // The required constraints are those the solver was made with: keeps the priorities above the
    // first one that changed, and solves that one and the ones below it again.
    void solveChangedTiers() {
        auto next = optional.begin();
        size_t keep = 0;
        while (keep < tiers.size() && next != optional.end() && sameTier(tiers[keep], *next)) {
            ++keep;
            ++next;
        }
        if (keep == tiers.size() && next == optional.end()) {
            ++counts.unchanged;
            return;
        }
        for (size_t i = tiers.size(); i-- > keep;)
            for (const auto &constraint : tiers[i].frozen) solver.removeConstraint(constraint);
        for (size_t i = tiers.size(); i-- > keep;) lspinRemovals += tiers[i].frozen.size();
        tiers.resize(keep);
        solvePriorities(next);
    }

    // Adds every constraint to an empty solver in order. A required constraint that conflicts
    // with the ones added before it is broken: the layout goes on without it and the conflict is
    // logged, rather than the whole layout being abandoned.
    void solveFromScratch() {
        reset();
        ++counts.rebuilds;
        std::map<Key, kiwi::Constraint> previouslyBroken;
        previouslyBroken.swap(broken);
        scratchRequired.clear();
        scratchRootSize = [root bounds].size;
        for (const Item &item : required) scratchRequired.emplace(item.key, item.constraint);
        auto addRequired = [&](const kiwi::Constraint &constraint, const Item *item) {
            try {
                solver.addConstraint(constraint);
            } catch (const kiwi::UnsatisfiableConstraint &) {
                // The root's size is added first, to an empty solver: only a constraint of the item can conflict.
                broken.emplace(item->key, constraint);
                auto known = previouslyBroken.find(item->key);
                if (known != previouslyBroken.end() && sameConstraint(known->second, constraint)) return;
                NSLog(@"Unable to simultaneously satisfy constraints. Will attempt to recover by breaking constraint %@",
                      item->source ? [item->source description] : @"(a view frame)");
            }
        };
        for (const kiwi::Constraint &constraint : rootSize)
            solver.addConstraint(constraint);
        for (const Item &item : required)
            addRequired(item.constraint, &item);
        solvePriorities(optional.begin());
        solved = true;
    }

    // Solves the optional constraints from the given priority down. Each priority is solved with
    // the higher ones fixed at what they reached: satisfied ones become required, and unsatisfied
    // ones keep the residual they were left with. Those fixes stay in the solver with their tier.
    void solvePriorities(std::map<double, std::vector<Soft>, std::greater<double>>::const_iterator from) {
        for (; from != optional.end(); ++from) {
            ++counts.tierSolves;
            tiers.push_back(Tier{from->first, from->second, {}});
            Tier &tier = tiers.back();
            std::vector<kiwi::Constraint> soft;
            soft.reserve(tier.items.size());
            double tierStarted = lspinNow();
            for (const Soft &item : tier.items) {
                soft.push_back(item.constraint | 1.0);
                solver.addConstraint(soft.back());
            }
            double tierAdded = lspinNow();
            solver.updateVariables();
            double tierUpdated = lspinNow();
            for (const Soft &item : tier.items) {
                if (satisfied(item.constraint))
                    tier.frozen.push_back(item.constraint | kiwi::strength::required);
                else
                    tier.frozen.push_back(item.constraint.expression() == item.constraint.expression().value());
            }
            double tierFrozen = lspinNow();
            for (const auto &constraint : soft) solver.removeConstraint(constraint);
            lspinRemovals += soft.size();
            double tierRemoved = lspinNow();
            for (const auto &constraint : tier.frozen) solver.addConstraint(constraint);
            if (tierStarted) {
                lspinTierAddUs += tierAdded - tierStarted; lspinTierUpdateUs += tierUpdated - tierAdded;
                lspinTierRemoveUs += tierRemoved - tierFrozen; lspinTierRefreezeUs += lspinNow() - tierRemoved;
            }
        }
        solver.updateVariables();
    }

    void applyResults() {
        // Convert every result before changing any ancestor frame.
        std::vector<std::pair<NSView *, NSRect>> frames;
        for (NSView *view : traversal) {
            if (view == root || [view translatesAutoresizingMaskIntoConstraints]) continue;
            Geometry &g = geometry.at(view);
            NSView *parent = [view superview];
            Geometry &p = geometry.at(parent);
            NSRect relative = NSMakeRect(g.x.value() - p.x.value(), g.y.value() - p.y.value(),
                                         g.width.value(), g.height.value());
            if (![parent isFlipped])
                relative.origin.y = p.height.value() - relative.origin.y - relative.size.height;
            // A clip view's bounds origin is its scroll position, which is no layout input: the view
            // it scrolls keeps its frame, or every layout pass would scroll the document back.
            // Test: tests/appkit-layout-clipview-document-keeps-frame.m
            if (![parent isKindOfClass:[NSClipView class]]) {
                relative.origin.x += [parent bounds].origin.x;
                relative.origin.y += [parent bounds].origin.y;
            }
            frames.push_back(std::make_pair(view, relative));
        }
        NSMutableArray *keep = [NSMutableArray arrayWithCapacity:frames.size()];
        for (auto &entry : frames) [keep addObject:entry.first];
        for (auto &entry : frames) {
            // The frames set here are the result of this pass, not new input to the next one.
            NSView *previous = viewBeingPlaced;
            viewBeingPlaced = entry.first;
            NSRect before = [entry.first frame];
            @try {
                if (!nearlyEqual(before, entry.second))
                    [entry.first setFrame:entry.second];
            } @finally {
                viewBeingPlaced = previous;
            }
            // QUIRK: the superview's -layout runs after a pass gave a view that translates no autoresizing mask a
            // new frame, also when nothing else marked the superview. Not documented. Evidence (tier 2): black-box
            // observation on macOS 26.1, P22 prints only frames: a document view with only minimum-size constraints
            // is at the host's size after every pass when the host's -layout sets it (idle, document-layout and
            // sibling-constraint passes included), and at the 200 x 200 minimum when nothing does. That the host's
            // -layout is what runs after each pass is inferred from those frames, not counted.
            // Test: tests/appkit-layout-superview-layout-after-solve.m
            if (!NSEqualRects(before, [entry.first frame]))
                [[entry.first superview] _solverMovedSubview];
            // What the host's -layout made of the frame is the settled one.
            ViewReads &reads = geometry.at(entry.first).reads;
            reads.placed = true;
            reads.applied = [entry.first frame];
        }
        for (NSLayoutGuide *guide : guides) {
            NSView *owner = [guide owningView];
            if (owner == nil || !seen.count(owner)) continue;
            Geometry &g = geometry.at(guide), &p = geometry.at(owner);
            NSRect relative = NSMakeRect(g.x.value() - p.x.value(), g.y.value() - p.y.value(), g.width.value(), g.height.value());
            if (![owner isFlipped])
                relative.origin.y = p.height.value() - relative.origin.y - relative.size.height;
            [guide setFrame:relative];
        }
    }
};
}

@interface _NSViewLayoutEngines : NSObject {
@public
    Engine *layout;
    Engine *fit;
    uint64_t generations[2];
    // The generation of the latest change in this content view's window that the window fit reads.
    uint64_t windowFitStructural;
}
@end

@implementation _NSViewLayoutEngines
- (void) dealloc {
    delete layout;
    delete fit;
    [super dealloc];
}
@end

static char layoutEnginesKey;

static _NSViewLayoutEngines *layoutEngines(NSView *view, bool create) {
    _NSViewLayoutEngines *engines = objc_getAssociatedObject(view, &layoutEnginesKey);
    if (engines == nil && create) {
        engines = [[_NSViewLayoutEngines alloc] init];
        objc_setAssociatedObject(view, &layoutEnginesKey, engines, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [engines release];
    }
    return engines;
}

// The view's engine of the given kind, or a temporary one (deleted by the caller) when the
// persistent one is in the middle of a pass further up the stack.
static Engine *engineFor(NSView *view, Engine::Mode mode, bool *temporary) {
    _NSViewLayoutEngines *engines = layoutEngines(view, true);
    Engine *&engine = mode == Engine::LayoutMode ? engines->layout : engines->fit;
    if (engine == nullptr)
        engine = new Engine(mode);
    *temporary = engine->busy;
    return engine->busy ? new Engine(mode) : engine;
}

void DarlingLayoutInputsChangedInWindow(NSWindow *window) {
    uint64_t generation = __atomic_add_fetch(&layoutGeneration, 1, __ATOMIC_RELAXED);
    advance(&structuralGeneration, generation);
    // A view in no window is in no window's fit. A window whose content view has no engines has not been fitted yet.
    _NSViewLayoutEngines *engines = window ? layoutEngines([window contentView], false) : nil;
    if (engines != nil)
        advance(&engines->windowFitStructural, generation);
}

uint64_t DarlingLayoutLastGeneration(NSView *root, DarlingLayoutKind kind) {
    _NSViewLayoutEngines *engines = layoutEngines(root, false);
    return engines ? engines->generations[kind] : 0;
}

void DarlingLayoutSetLastGeneration(NSView *root, DarlingLayoutKind kind, uint64_t generation) {
    layoutEngines(root, true)->generations[kind] = generation;
}

DarlingLayoutSolveCounts DarlingLayoutSolveStatistics(NSView *root, DarlingLayoutKind kind) {
    _NSViewLayoutEngines *engines = layoutEngines(root, false);
    Engine *engine = engines ? (kind == DarlingLayoutKindLayout ? engines->layout : engines->fit) : nullptr;
    DarlingLayoutSolveCounts none = {0, 0, 0, 0};
    return engine ? engine->solveCounts() : none;
}

BOOL DarlingLayoutPassNeeded(NSView *root, DarlingLayoutKind kind) {
    uint64_t current = DarlingLayoutGeneration();
    _NSViewLayoutEngines *engines = layoutEngines(root, false);
    uint64_t last = engines ? engines->generations[kind] : 0;
    if (last == current)
        return NO;
    Engine *engine = engines ? (kind == DarlingLayoutKindLayout ? engines->layout : engines->fit) : nullptr;
    uint64_t structural = __atomic_load_n(kind == DarlingLayoutKindLayout ? &structuralGeneration : &fitStructuralGeneration,
                                          __ATOMIC_RELAXED);
    if (kind == DarlingLayoutKindWindowFit && engines != nil)
        structural = std::max(structural, __atomic_load_n(&engines->windowFitStructural, __ATOMIC_RELAXED));
    if (engine == nullptr || structural > last ||
        !engine->intrinsicSizesUnchanged(root, last))
        return YES;
    engines->generations[kind] = current;
    return NO;
}

BOOL DarlingLayoutViewAnswersAsRead(NSView *view, NSView *root) {
    _NSViewLayoutEngines *engines = layoutEngines(root, false);
    return engines != nil && engines->layout != nullptr && engines->layout->answerOf(view) == Engine::Same;
}

NSSize DarlingLayoutFittingSize(NSView *root) {
    bool temporary;
    Engine *engine = engineFor(root, Engine::FitMode, &temporary);
    NSSize result = NSZeroSize;
    try { engine->fit(root, NSZeroSize, NSLayoutPriorityFittingSizeCompression, false, &result); }
    catch (const std::exception &error) {
        NSLog(@"Unable to simultaneously satisfy constraints: %s", error.what());
        result = NSZeroSize;
    }
    if (temporary) delete engine;
    else engine->forgetReads();
    return result;
}

void DarlingLayoutSubtree(NSView *root) {
    bool temporary;
    Engine *engine = engineFor(root, Engine::LayoutMode, &temporary);
    if (lspinOn()) { ++lspinCalls; if (temporary) ++lspinTemporary; DarlingLayoutTraceEvent(temporary ? "layout-call-temporary-engine" : "layout-call", root, NULL, 0); }
    try { engine->layout(root); }
    catch (const std::exception &error) {
        NSLog(@"Unable to simultaneously satisfy constraints: %s", error.what());
    }
    if (temporary) delete engine;
}

NSSize DarlingLayoutPreferredSize(NSView *root, NSSize currentSize) {
    bool temporary;
    Engine *engine = engineFor(root, Engine::FitMode, &temporary);
    NSSize result = currentSize;
    try {
        if (!engine->fit(root, currentSize, NSLayoutPriorityWindowSizeStayPut, true, &result))
            result = currentSize;
    } catch (const std::exception &error) {
        // The layout pass that follows reports the unsatisfiable constraints.
        result = currentSize;
    }
    if (temporary) delete engine;
    return result;
}
