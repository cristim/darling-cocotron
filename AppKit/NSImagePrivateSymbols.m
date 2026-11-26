/*
 This file is part of Darling.

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

// The private symbol image factory, as a category so that it does not touch NSImage.m, and the glyphs the system
// symbols draw.

#import <AppKit/AppKit.h>

@interface NSImage (NSImagePrivateSymbols)
+ (instancetype) imageWithPrivateSystemSymbolName: (NSString *) name accessibilityDescription: (NSString *) description;
@end

@implementation NSImage (NSImagePrivateSymbols)

// Not in the public headers (GUESS from the name: the SF Symbols that are private to Apple's applications). There is no
// symbol artwork for either set here, so it makes what the public name makes.
+ (instancetype) imageWithPrivateSystemSymbolName: (NSString *) name accessibilityDescription: (NSString *) description {
    return [self imageWithSystemSymbolName: name accessibilityDescription: description];
}

@end

// Drawn glyphs for system symbol names. Darling ships no SF Symbols artwork, so each glyph here is a plain stroked
// outline of my own design, drawn in code in the unit square. The names come from the symbol requests a Notes run
// logs (rung 4) and their public meaning; the shapes are GUESS and copy no Apple asset. A name without a glyph draws
// the generic rounded square of +[NSImage imageWithSystemSymbolName:...].

@interface NSImageSymbolConfiguration (NSImagePlaceholder)
+ (void) _drawPlaceholderOfSize: (NSSize) size;
@end

@interface _NSSymbolImageRep : NSCustomImageRep {
    NSString *_symbolName;
}
+ (instancetype) repWithSymbolName: (NSString *) name size: (NSSize) size;
- (NSString *) symbolName;
@end

// The drawing area (a square, y up) and the stroke width.
typedef struct {
    NSRect box;
    CGFloat line;
} Glyph;

static NSPoint pt(Glyph g, CGFloat x, CGFloat y) {
    return NSMakePoint(NSMinX(g.box) + x * NSWidth(g.box), NSMinY(g.box) + y * NSHeight(g.box));
}

static NSRect rect(Glyph g, CGFloat x, CGFloat y, CGFloat w, CGFloat h) {
    return NSMakeRect(NSMinX(g.box) + x * NSWidth(g.box), NSMinY(g.box) + y * NSHeight(g.box), w * NSWidth(g.box),
                      h * NSHeight(g.box));
}

static NSBezierPath *newPath(Glyph g) {
    NSBezierPath *path = [NSBezierPath bezierPath];
    [path setLineWidth: g.line];
    [path setLineCapStyle: NSRoundLineCapStyle];
    [path setLineJoinStyle: NSRoundLineJoinStyle];
    return path;
}

static void strokeLines(Glyph g, BOOL closed, int count, const CGFloat *xy) {
    NSBezierPath *path = newPath(g);
    for (int i = 0; i < count; i++) {
        if (i == 0)
            [path moveToPoint: pt(g, xy[0], xy[1])];
        else
            [path lineToPoint: pt(g, xy[2 * i], xy[2 * i + 1])];
    }
    if (closed)
        [path closePath];
    [path stroke];
}

static void strokeLine(Glyph g, CGFloat x0, CGFloat y0, CGFloat x1, CGFloat y1) {
    CGFloat xy[4] = {x0, y0, x1, y1};
    strokeLines(g, NO, 2, xy);
}

static void strokeRounded(Glyph g, NSRect r, CGFloat radius) {
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect: r xRadius: radius * NSWidth(g.box)
                                                         yRadius: radius * NSWidth(g.box)];
    [path setLineWidth: g.line];
    [path stroke];
}

static void strokeOval(Glyph g, NSRect r) {
    NSBezierPath *path = [NSBezierPath bezierPathWithOvalInRect: r];
    [path setLineWidth: g.line];
    [path stroke];
}

static void fillDot(Glyph g, CGFloat x, CGFloat y, CGFloat radius) {
    NSPoint c = pt(g, x, y);
    CGFloat r = radius * NSWidth(g.box);
    [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(c.x - r, c.y - r, 2 * r, 2 * r)] fill];
}

// A pencil from its tip to its end, half a width of h (unit square units): a body with a pointed tip.
static void strokePencil(Glyph g, CGFloat x0, CGFloat y0, CGFloat x1, CGFloat y1, CGFloat h) {
    CGFloat length = hypot(x1 - x0, y1 - y0), ux = (x1 - x0) / length, uy = (y1 - y0) / length;
    CGFloat nx = -uy * h, ny = ux * h, bx = x0 + ux * 2.5 * h, by = y0 + uy * 2.5 * h;
    CGFloat xy[10] = {x0, y0, bx + nx, by + ny, x1 + nx, y1 + ny, x1 - nx, y1 - ny, bx - nx, by - ny};
    strokeLines(g, YES, 5, xy);
}

static void drawFolder(Glyph g, BOOL fill, BOOL badge) {
    NSBezierPath *path = newPath(g);
    // The outline starts and ends short of the lower right corner when a plus badge sits there.
    [path moveToPoint: pt(g, badge ? 0.52 : 1.0, 0.08)];
    [path lineToPoint: pt(g, 0.0, 0.08)];
    [path lineToPoint: pt(g, 0.0, 0.9)];
    [path lineToPoint: pt(g, 0.38, 0.9)];
    [path lineToPoint: pt(g, 0.5, 0.76)];
    [path lineToPoint: pt(g, 1.0, 0.76)];
    [path lineToPoint: pt(g, 1.0, badge ? 0.5 : 0.08)];
    if (!badge)
        [path closePath];
    if (fill)
        [path fill];
    [path stroke];
    if (badge) {
        strokeLine(g, 0.8, 0.0, 0.8, 0.4);
        strokeLine(g, 0.6, 0.2, 1.0, 0.2);
    }
}

static void drawSidebar(Glyph g) {
    strokeRounded(g, rect(g, 0, 0.12, 1, 0.76), 0.14);
    strokeLine(g, 0.36, 0.12, 0.36, 0.88);
}

static void drawSquareAndPencil(Glyph g) {
    NSBezierPath *path = newPath(g);
    CGFloat r = 0.12 * NSWidth(g.box);
    [path moveToPoint: pt(g, 0.52, 0.92)];
    [path appendBezierPathWithArcFromPoint: pt(g, 0.0, 0.92) toPoint: pt(g, 0.0, 0.5) radius: r];
    [path appendBezierPathWithArcFromPoint: pt(g, 0.0, 0.08) toPoint: pt(g, 0.5, 0.08) radius: r];
    [path appendBezierPathWithArcFromPoint: pt(g, 0.92, 0.08) toPoint: pt(g, 0.92, 0.5) radius: r];
    [path lineToPoint: pt(g, 0.92, 0.42)];
    [path stroke];
    strokePencil(g, 0.4, 0.34, 0.98, 0.92, 0.075);
}

static void drawList(Glyph g) {
    for (int i = 0; i < 3; i++) {
        CGFloat y = 0.84 - 0.34 * i;
        fillDot(g, 0.06, y, 0.5 * g.line / NSWidth(g.box) + 0.025);
        strokeLine(g, 0.3, y, 1.0, y);
    }
}

// Three dots, optionally in a circle (outline, or a disc with the dots cut out).
static void drawEllipsis(Glyph g, BOOL circle, BOOL fill) {
    NSRect disc = NSInsetRect(g.box, g.line / 2, g.line / 2);
    if (!circle) {
        for (int i = 0; i < 3; i++)
            fillDot(g, 0.15 + 0.35 * i, 0.5, 0.09);
        return;
    }
    if (!fill) {
        strokeOval(g, disc);
        for (int i = 0; i < 3; i++)
            fillDot(g, 0.27 + 0.23 * i, 0.5, 0.075);
        return;
    }
    NSBezierPath *path = [NSBezierPath bezierPathWithOvalInRect: disc];
    for (int i = 0; i < 3; i++) {
        NSPoint c = pt(g, 0.27 + 0.23 * i, 0.5);
        CGFloat radius = 0.075 * NSWidth(g.box);
        [path appendBezierPathWithOvalInRect: NSMakeRect(c.x - radius, c.y - radius, 2 * radius, 2 * radius)];
    }
    [path setWindingRule: NSEvenOddWindingRule];
    [path fill];
}

// "Aa": a capital A and a small a.
static void drawTextFormat(Glyph g) {
    CGFloat capital[6] = {0.0, 0.1, 0.27, 0.88, 0.54, 0.1};
    strokeLines(g, NO, 3, capital);
    strokeLine(g, 0.08, 0.38, 0.46, 0.38);
    strokeOval(g, rect(g, 0.56, 0.1, 0.3, 0.36));
    strokeLine(g, 0.86, 0.1, 0.86, 0.46);
}

static void drawCheckmark(Glyph g, CGFloat x, CGFloat y, CGFloat size) {
    CGFloat xy[6] = {x, y + 0.5 * size, x + 0.35 * size, y, x + size, y + size};
    strokeLines(g, NO, 3, xy);
}

static NSBezierPath *checkmarkCutout(Glyph g) {
    static const CGFloat pts[12] = {0.25, 0.51, 0.43, 0.34, 0.72, 0.68, 0.78, 0.62, 0.43, 0.23, 0.31, 0.45};
    NSBezierPath *path = [NSBezierPath bezierPath];
    [path moveToPoint: pt(g, pts[0], pts[1])];
    for (int i = 1; i < 6; i++)
        [path lineToPoint: pt(g, pts[2 * i], pts[2 * i + 1])];
    [path closePath];
    return path;
}

static void drawChecklist(Glyph g) {
    for (int i = 0; i < 2; i++) {
        CGFloat y = 0.56 - 0.46 * i;
        drawCheckmark(g, 0.0, y, 0.3);
        strokeLine(g, 0.5, y + 0.16, 1.0, y + 0.16);
    }
}

static void drawTable(Glyph g) {
    strokeRounded(g, rect(g, 0, 0.08, 1, 0.84), 0.1);
    strokeLine(g, 0.0, 0.64, 1.0, 0.64);
    strokeLine(g, 0.0, 0.36, 1.0, 0.36);
    strokeLine(g, 0.5, 0.08, 0.5, 0.92);
}

static void drawGrid(Glyph g) {
    for (int row = 0; row < 2; row++)
        for (int column = 0; column < 2; column++)
            strokeRounded(g, rect(g, column * 0.56, row * 0.56, 0.44, 0.44), 0.08);
}

// A framed picture of a hill and a sun; the stacked variant has a second frame behind it.
static void drawPhoto(Glyph g, BOOL stacked) {
    CGFloat w = stacked ? 0.82 : 1.0, h = stacked ? 0.68 : 0.84;
    if (stacked) {
        CGFloat back[6] = {0.16, 0.8, 0.16, 0.94, 0.96, 0.94};
        strokeLines(g, NO, 3, back);
        strokeLine(g, 0.96, 0.94, 0.96, 0.3);
    }
    NSRect frame = rect(g, 0, stacked ? 0.0 : 0.08, w, h);
    strokeRounded(g, frame, 0.08);
    CGFloat hill[8] = {0.0, 0.18, 0.3, 0.5, 0.5, 0.3, 0.8, 0.6};
    NSBezierPath *path = newPath(g);
    for (int i = 0; i < 4; i++) {
        NSPoint p = NSMakePoint(NSMinX(frame) + hill[2 * i] * NSWidth(frame),
                                NSMinY(frame) + hill[2 * i + 1] * NSHeight(frame));
        if (i == 0)
            [path moveToPoint: p];
        else
            [path lineToPoint: p];
    }
    [path stroke];
    fillDot(g, 0.72 * w, (stacked ? 0.0 : 0.08) + 0.75 * h, 0.07);
}

// A sheet with folded text lines.
static void drawDocument(Glyph g) {
    strokeRounded(g, rect(g, 0.12, 0.0, 0.76, 1.0), 0.1);
    strokeLine(g, 0.3, 0.7, 0.7, 0.7);
    strokeLine(g, 0.3, 0.48, 0.7, 0.48);
    strokeLine(g, 0.3, 0.26, 0.55, 0.26);
}

// One wire bent three times: inner end, over the top, down, round the bottom, up the left, over the top again.
static void drawPaperclip(Glyph g) {
    NSBezierPath *path = newPath(g);
    CGFloat width = NSWidth(g.box);
    [path moveToPoint: pt(g, 0.46, 0.36)];
    [path lineToPoint: pt(g, 0.46, 0.64)];
    [path appendBezierPathWithArcWithCenter: pt(g, 0.54, 0.64) radius: 0.08 * width startAngle: 180 endAngle: 0
                                  clockwise: YES];
    [path lineToPoint: pt(g, 0.62, 0.24)];
    [path appendBezierPathWithArcWithCenter: pt(g, 0.46, 0.24) radius: 0.16 * width startAngle: 0 endAngle: 180
                                  clockwise: YES];
    [path lineToPoint: pt(g, 0.3, 0.76)];
    [path appendBezierPathWithArcWithCenter: pt(g, 0.5, 0.76) radius: 0.2 * width startAngle: 180 endAngle: 0
                                  clockwise: YES];
    [path lineToPoint: pt(g, 0.7, 0.5)];
    [path stroke];
}

static void drawTrash(Glyph g) {
    strokeLine(g, 0.0, 0.82, 1.0, 0.82);
    CGFloat lid[8] = {0.34, 0.82, 0.34, 0.96, 0.66, 0.96, 0.66, 0.82};
    strokeLines(g, NO, 4, lid);
    CGFloat bin[8] = {0.1, 0.82, 0.2, 0.04, 0.8, 0.04, 0.9, 0.82};
    strokeLines(g, NO, 4, bin);
    strokeLine(g, 0.4, 0.6, 0.4, 0.26);
    strokeLine(g, 0.6, 0.6, 0.6, 0.26);
}

static void drawShare(Glyph g) {
    CGFloat tray[8] = {0.3, 0.4, 0.04, 0.4, 0.04, 0.0, 0.96, 0.0};
    strokeLines(g, NO, 4, tray);
    strokeLines(g, NO, 3, (CGFloat[6]) {0.96, 0.0, 0.96, 0.4, 0.7, 0.4});
    strokeLine(g, 0.5, 0.22, 0.5, 0.98);
    strokeLines(g, NO, 3, (CGFloat[6]) {0.3, 0.76, 0.5, 0.98, 0.7, 0.76});
}

// A disc ring around a glyph: the badge circles of the info, plus and person symbols.
static void drawRing(Glyph g, BOOL fill, NSBezierPath *cutOuts) {
    NSRect disc = NSInsetRect(g.box, g.line / 2, g.line / 2);
    if (!fill) {
        strokeOval(g, disc);
        return;
    }
    NSBezierPath *path = [NSBezierPath bezierPathWithOvalInRect: disc];
    [path appendBezierPath: cutOuts];
    [path setWindingRule: NSEvenOddWindingRule];
    [path fill];
}

static NSBezierPath *dotPath(Glyph g, CGFloat x, CGFloat y, CGFloat radius) {
    NSPoint c = pt(g, x, y);
    CGFloat r = radius * NSWidth(g.box);
    return [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(c.x - r, c.y - r, 2 * r, 2 * r)];
}

// The lowercase i of the info symbols: a dot over a bar.
static void drawInfo(Glyph g, BOOL fill) {
    NSBezierPath *cuts = [NSBezierPath bezierPath];
    [cuts appendBezierPath: dotPath(g, 0.5, 0.73, 0.06)];
    [cuts appendBezierPath: [NSBezierPath bezierPathWithRoundedRect: rect(g, 0.44, 0.24, 0.12, 0.34)
                                                            xRadius: 0.03 * NSWidth(g.box)
                                                            yRadius: 0.03 * NSWidth(g.box)]];
    drawRing(g, fill, cuts);
    if (!fill) {
        fillDot(g, 0.5, 0.73, 0.05);
        strokeLine(g, 0.5, 0.28, 0.5, 0.54);
    }
}

static void drawPersonCircle(Glyph g, BOOL fill) {
    NSBezierPath *cuts = [NSBezierPath bezierPath];
    [cuts appendBezierPath: dotPath(g, 0.5, 0.62, 0.12)];
    NSBezierPath *shoulders = [NSBezierPath bezierPath];
    [shoulders moveToPoint: pt(g, 0.2, 0.2)];
    [shoulders appendBezierPathWithArcWithCenter: pt(g, 0.5, 0.2) radius: 0.3 * NSWidth(g.box) startAngle: 180
                                        endAngle: 0 clockwise: YES];
    [shoulders closePath];
    [cuts appendBezierPath: shoulders];
    drawRing(g, fill, cuts);
    if (!fill) {
        strokeOval(g, rect(g, 0.38, 0.5, 0.24, 0.24));
        NSBezierPath *body = newPath(g);
        [body moveToPoint: pt(g, 0.2, 0.2)];
        [body appendBezierPathWithArcWithCenter: pt(g, 0.5, 0.2) radius: 0.3 * NSWidth(g.box) startAngle: 180
                                       endAngle: 0 clockwise: YES];
        [body stroke];
    }
}

static void drawPlusCircle(Glyph g) {
    strokeOval(g, NSInsetRect(g.box, g.line / 2, g.line / 2));
    strokeLine(g, 0.5, 0.26, 0.5, 0.74);
    strokeLine(g, 0.26, 0.5, 0.74, 0.5);
}

static void drawArrowHead(Glyph g, CGFloat x, CGFloat y, CGFloat dy) {
    strokeLines(g, NO, 3, (CGFloat[6]) {x - 0.16, y - dy * 0.18, x, y, x + 0.16, y - dy * 0.18});
}

// An up arrow beside a down arrow.
static void drawUpDown(Glyph g) {
    strokeLine(g, 0.3, 0.08, 0.3, 0.96);
    drawArrowHead(g, 0.3, 0.96, 1);
    strokeLine(g, 0.74, 0.92, 0.74, 0.04);
    drawArrowHead(g, 0.74, 0.04, -1);
}

static void drawWaveform(Glyph g) {
    static const CGFloat heights[7] = {0.2, 0.5, 0.8, 0.45, 0.9, 0.5, 0.25};
    for (int i = 0; i < 7; i++) {
        CGFloat x = 0.04 + i * 0.153;
        strokeLine(g, x, 0.5 - heights[i] / 2, x, 0.5 + heights[i] / 2);
    }
}

static void drawLock(Glyph g) {
    strokeRounded(g, rect(g, 0.1, 0.0, 0.8, 0.54), 0.1);
    NSBezierPath *shackle = newPath(g);
    [shackle moveToPoint: pt(g, 0.25, 0.54)];
    [shackle lineToPoint: pt(g, 0.25, 0.7)];
    [shackle appendBezierPathWithArcWithCenter: pt(g, 0.5, 0.7) radius: 0.25 * NSWidth(g.box) startAngle: 180
                                      endAngle: 0 clockwise: YES];
    [shackle lineToPoint: pt(g, 0.75, 0.54)];
    [shackle stroke];
    fillDot(g, 0.5, 0.28, 0.06);
}

// Two chain links, the second with a plus badge.
static void drawLink(Glyph g, BOOL badge) {
    NSBezierPath *left = [NSBezierPath bezierPathWithRoundedRect: rect(g, 0.0, 0.5, 0.52, 0.3) xRadius: 0.15 * NSWidth(g.box)
                                                         yRadius: 0.15 * NSWidth(g.box)];
    [left setLineWidth: g.line];
    [left stroke];
    NSBezierPath *right = [NSBezierPath bezierPathWithRoundedRect: rect(g, 0.38, 0.2, 0.52, 0.3) xRadius: 0.15 * NSWidth(g.box)
                                                          yRadius: 0.15 * NSWidth(g.box)];
    [right setLineWidth: g.line];
    [right stroke];
    if (badge) {
        strokeLine(g, 0.82, 0.62, 0.82, 0.96);
        strokeLine(g, 0.65, 0.79, 0.99, 0.79);
    }
}

static void drawCalendar(Glyph g) {
    strokeRounded(g, rect(g, 0.0, 0.0, 1.0, 0.86), 0.1);
    strokeLine(g, 0.0, 0.62, 1.0, 0.62);
    strokeLine(g, 0.28, 0.78, 0.28, 0.98);
    strokeLine(g, 0.72, 0.78, 0.72, 0.98);
    for (int i = 0; i < 3; i++)
        fillDot(g, 0.25 + 0.25 * i, 0.38, 0.05);
}

static void drawMagnifier(Glyph g) {
    strokeOval(g, rect(g, 0.0, 0.3, 0.68, 0.68));
    strokeLine(g, 0.6, 0.36, 1.0, 0.0);
}

static void drawChevron(Glyph g, NSString *direction) {
    CGFloat right[6] = {0.3, 0.04, 0.74, 0.5, 0.3, 0.96};
    CGFloat left[6] = {0.7, 0.04, 0.26, 0.5, 0.7, 0.96};
    CGFloat up[6] = {0.04, 0.3, 0.5, 0.74, 0.96, 0.3};
    CGFloat down[6] = {0.04, 0.7, 0.5, 0.26, 0.96, 0.7};
    const CGFloat *xy = right;
    if ([direction isEqualToString: @"left"] || [direction isEqualToString: @"backward"])
        xy = left;
    else if ([direction isEqualToString: @"up"])
        xy = up;
    else if ([direction isEqualToString: @"down"])
        xy = down;
    strokeLines(g, NO, 3, xy);
}

// Draws the glyph for name; NO for a name it has no glyph for.
static BOOL drawNamedGlyph(NSString *name, Glyph g) {
    if ([name isEqualToString: @"folder"] || [name isEqualToString: @"folder.fill"])
        drawFolder(g, [name hasSuffix: @".fill"], NO);
    else if ([name isEqualToString: @"folder.badge.plus"])
        drawFolder(g, NO, YES);
    else if ([name isEqualToString: @"sidebar.left"] || [name isEqualToString: @"sidebar.leading"])
        drawSidebar(g);
    else if ([name isEqualToString: @"square.and.pencil"])
        drawSquareAndPencil(g);
    else if ([name isEqualToString: @"list.bullet"])
        drawList(g);
    else if ([name isEqualToString: @"ellipsis"])
        drawEllipsis(g, NO, NO);
    else if ([name isEqualToString: @"ellipsis.circle"] || [name isEqualToString: @"ellipsis.circle.fill"])
        drawEllipsis(g, YES, [name hasSuffix: @".fill"]);
    else if ([name isEqualToString: @"textformat"] || [name isEqualToString: @"textformat.alt"])
        drawTextFormat(g);
    else if ([name isEqualToString: @"checklist"])
        drawChecklist(g);
    else if ([name isEqualToString: @"tablecells"] || [name isEqualToString: @"tablecells.badge.ellipsis"]) {
        drawTable(g);
        if ([name hasSuffix: @".ellipsis"]) {
            Glyph badge = {rect(g, 0.56, 0.0, 0.44, 0.44), MAX(1.0, g.line * 0.75)};
            drawEllipsis(badge, YES, YES);
        }
    }
    else if ([name isEqualToString: @"square.grid.2x2"])
        drawGrid(g);
    else if ([name isEqualToString: @"photo"] || [name isEqualToString: @"photo.on.rectangle"])
        drawPhoto(g, [name hasSuffix: @".rectangle"]);
    else if ([name isEqualToString: @"document"] || [name isEqualToString: @"doc.text"])
        drawDocument(g);
    else if ([name isEqualToString: @"paperclip"])
        drawPaperclip(g);
    else if ([name isEqualToString: @"trash"])
        drawTrash(g);
    else if ([name isEqualToString: @"square.and.arrow.up"])
        drawShare(g);
    else if ([name hasPrefix: @"info.circle"])
        drawInfo(g, [name hasSuffix: @".fill"]);
    else if ([name hasPrefix: @"person.crop.circle"])
        drawPersonCircle(g, [name hasSuffix: @".fill"]);
    else if ([name isEqualToString: @"plus.circle"])
        drawPlusCircle(g);
    else if ([name isEqualToString: @"arrow.up.arrow.down"])
        drawUpDown(g);
    else if ([name isEqualToString: @"waveform"])
        drawWaveform(g);
    else if ([name isEqualToString: @"lock"])
        drawLock(g);
    else if ([name isEqualToString: @"link"] || [name isEqualToString: @"link.badge.plus"])
        drawLink(g, [name hasSuffix: @".plus"]);
    else if ([name isEqualToString: @"calendar"])
        drawCalendar(g);
    else if ([name isEqualToString: @"magnifyingglass"])
        drawMagnifier(g);
    else if ([name hasPrefix: @"chevron."])
        drawChevron(g, [name substringFromIndex: 8]);
    else if ([name isEqualToString: @"checkmark"])
        drawCheckmark(g, 0.05, 0.25, 0.9);
    else if ([name isEqualToString: @"circle"]) {
        Glyph cg = {NSInsetRect(g.box, 0.18 * NSWidth(g.box), 0.18 * NSHeight(g.box)), g.line};
        drawRing(cg, NO, nil);
    } else if ([name isEqualToString: @"checkmark.circle"]) {
        Glyph cg = {NSInsetRect(g.box, 0.18 * NSWidth(g.box), 0.18 * NSHeight(g.box)), g.line};
        drawRing(cg, NO, nil);
        drawCheckmark(cg, 0.25, 0.28, 0.50);
    } else if ([name isEqualToString: @"checkmark.circle.fill"]) {
        Glyph cg = {NSInsetRect(g.box, 0.18 * NSWidth(g.box), 0.18 * NSHeight(g.box)), g.line};
        drawRing(cg, YES, checkmarkCutout(cg));
    } else
        return NO;
    return YES;
}

// Observation tooling: the names of the symbols apps ask for that have no glyph here, once each.
static void logMissingGlyph(NSString *name) {
    static NSMutableSet *logged;
    BOOL first;
    @synchronized([_NSSymbolImageRep class]) {
        if (logged == nil)
            logged = [NSMutableSet new];
        NSString *key = name ?: @"(nil)";
        first = ![logged containsObject: key];
        [logged addObject: key];
    }
    if (first)
        NSLog(@"NSImage: no glyph for system symbol %@", name);
}

static void drawSymbol(NSString *name, NSSize size) {
    CGFloat line = MAX(1.0, size.width / 16.0);
    Glyph g = {NSInsetRect(NSMakeRect(0, 0, size.width, size.height), line * 0.75, line * 0.75), line};
    [[NSColor blackColor] set];
    if (!drawNamedGlyph(name, g)) {
        logMissingGlyph(name);
        [NSImageSymbolConfiguration _drawPlaceholderOfSize: size];
    }
}

// The image rep of a system symbol. Its drawing handler is rasterized at the resolution it is drawn at, so the
// glyph stays sharp when a toolbar draws it larger than its point size; the name survives copies of the image.
@implementation _NSSymbolImageRep

+ (instancetype) repWithSymbolName: (NSString *) name size: (NSSize) size {
    NSString *symbol = [[name copy] autorelease];
    _NSSymbolImageRep *rep = [[[self alloc] initWithSize: size
                                                 flipped: NO
                                          drawingHandler: ^BOOL(NSRect destination) {
                                              drawSymbol(symbol, destination.size);
                                              return YES;
                                          }] autorelease];
    rep->_symbolName = [symbol retain];
    return rep;
}

- (NSString *) symbolName {
    return _symbolName;
}

- (id) copyWithZone: (NSZone *) zone {
    _NSSymbolImageRep *copy = [super copyWithZone: zone];
    [copy->_symbolName retain];
    return copy;
}

- (void) dealloc {
    [_symbolName release];
    [super dealloc];
}

@end

// What NSImage.m asks of the symbol reps.
@interface NSCustomImageRep (NSImageSymbolReps)
+ (NSCustomImageRep *) _symbolRepWithName: (NSString *) name size: (NSSize) size;
- (NSString *) _symbolName;
@end

@implementation NSCustomImageRep (NSImageSymbolReps)

+ (NSCustomImageRep *) _symbolRepWithName: (NSString *) name size: (NSSize) size {
    return [_NSSymbolImageRep repWithSymbolName: name size: size];
}

- (NSString *) _symbolName {
    return [self isKindOfClass: [_NSSymbolImageRep class]] ? [(_NSSymbolImageRep *) self symbolName] : nil;
}

@end
