import Toybox.Graphics;
import Toybox.Lang;

// Shirt color by stage: gray, green, blue, gold.
// Shirt color by look: Classic gray tee, Runner red tank, Trainer blue top,
// then Pro purple, Gold, and Legend black.
const SQ_LOOK_SHIRTS = [0x8A8F98, 0xE63946, 0x3D5AFE, 0x7B2CBF, 0xFFB300, 0x111111];
const SQ_SKIN = 0xE0AC69;
const SQ_SKIN_SHADE = 0xB7814A;
const SQ_HAIR = 0x3B2A1A;
const SQ_SHORTS = 0x1F2A44;
const SQ_SHOES = 0x222222;
const SQ_WEIGHT = 0x555555;
const SQ_GOLD = 0xFFC83A;
const SQ_BELT = 0x5A3A1A;
const SQ_TATTOO = 0x6A3FA0;
const SQ_HEADPHONES = 0x222222;

// Scales a design-unit value (drawn at full size) by k.
function sqP(v as Lang.Number, k as Lang.Float) as Lang.Number {
    return (v * k).toNumber();
}

function sqPen(v as Lang.Number, k as Lang.Float) as Lang.Number {
    var p = sqP(v, k);
    return (p < 1) ? 1 : p;
}

function sqPoly(dc as Graphics.Dc, cx as Lang.Number, cy as Lang.Number, k as Lang.Float, pts as Lang.Array) as Void {
    var arr = new [pts.size()];
    for (var i = 0; i < pts.size(); i++) {
        arr[i] = [cx + sqP(pts[i][0], k), cy + sqP(pts[i][1], k)];
    }
    dc.fillPolygon(arr);
}

function sqRect(dc as Graphics.Dc, cx as Lang.Number, cy as Lang.Number, k as Lang.Float,
                x as Lang.Number, y as Lang.Number, w as Lang.Number, h as Lang.Number) as Void {
    dc.fillRectangle(cx + sqP(x, k), cy + sqP(y, k), sqPen(w, k), sqPen(h, k));
}

function sqCirc(dc as Graphics.Dc, cx as Lang.Number, cy as Lang.Number, k as Lang.Float,
                x as Lang.Number, y as Lang.Number, r as Lang.Number) as Void {
    dc.fillCircle(cx + sqP(x, k), cy + sqP(y, k), sqPen(r, k));
}

function sqLine(dc as Graphics.Dc, cx as Lang.Number, cy as Lang.Number, k as Lang.Float,
                x1 as Lang.Number, y1 as Lang.Number, x2 as Lang.Number, y2 as Lang.Number,
                pen as Lang.Number) as Void {
    dc.setPenWidth(sqPen(pen, k));
    dc.drawLine(cx + sqP(x1, k), cy + sqP(y1, k), cx + sqP(x2, k), cy + sqP(y2, k));
    dc.setPenWidth(1);
}

// Draws the person working out. Coordinates are in design units for a
// figure about 110 units tall, centered at (cx, cy). k scales the whole
// figure (about 0.6 keeps it readable on the round screen). stage (0-3)
// sets build and shirt, frame (0 or 1) alternates the curling arm, and
// look (0-5) adds the shop details.
function sqDrawPerson(dc as Graphics.Dc, cx as Lang.Number, cy as Lang.Number, k as Lang.Float,
                      stage as Lang.Number, frame as Lang.Number, look as Lang.Number) as Void {
    var sw = 13 + stage * 2;
    var tw = 4 + stage;
    var shirt = SQ_LOOK_SHIRTS[look];
    // Runner wears white shorts, the others navy.
    var shorts = (look == 1) ? 0xFFFFFF : SQ_SHORTS;

    // Halo and aura for the top looks
    if (look >= 4) {
        dc.setColor(0x2A3A22, Graphics.COLOR_TRANSPARENT);
        sqCirc(dc, cx, cy, k, 0, -6, 50);
    }
    if (look >= 5) {
        dc.setColor(SQ_GOLD, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy + sqP(-6, k), sqP(56, k));
        dc.setColor(0xFF7A1A, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy + sqP(-6, k), sqP(60, k));
    }

    // Legs: thigh, shin, shoe, and knee sleeves from look 2
    for (var s = -1; s <= 1; s += 2) {
        var lx = s * 5;
        dc.setColor(SQ_SKIN, Graphics.COLOR_TRANSPARENT);
        sqPoly(dc, cx, cy, k, [[lx - tw, 14], [lx + tw, 14], [lx + tw - 2, 36], [lx - tw + 2, 36]]);
        sqPoly(dc, cx, cy, k, [[lx - tw + 2, 36], [lx + tw - 2, 36], [lx + tw - 3, 50], [lx - tw + 3, 50]]);
        dc.setColor(SQ_SHOES, Graphics.COLOR_TRANSPARENT);
        sqRect(dc, cx, cy, k, lx - tw + 1, 50, 2 * tw - 2, 4);
        if (look >= 1) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            sqRect(dc, cx, cy, k, lx - tw + 1, 53, 2 * tw - 2, 1);
        }
        if (look >= 2) {
            dc.setColor(0x333333, Graphics.COLOR_TRANSPARENT);
            sqRect(dc, cx, cy, k, lx - tw, 28, 2 * tw, 4);
        }
    }

    // Shorts
    dc.setColor(shorts, Graphics.COLOR_TRANSPARENT);
    sqPoly(dc, cx, cy, k, [[-9, 4], [9, 4], [10, 15], [-10, 15]]);

    // Belt from look 3
    if (look >= 3) {
        dc.setColor(SQ_BELT, Graphics.COLOR_TRANSPARENT);
        sqRect(dc, cx, cy, k, -9, 1, 18, 3);
    }

    // Torso
    dc.setColor(shirt, Graphics.COLOR_TRANSPARENT);
    sqPoly(dc, cx, cy, k, [[-sw, -26], [sw, -26], [sw - 2, -8], [9, 4], [-9, 4], [-sw + 2, -8]]);

    // Gold trim and medal from look 4
    if (look >= 4) {
        sqLine(dc, cx, cy, k, -sw, -26, sw, -26, 2);
        sqLine(dc, cx, cy, k, sw, -26, sw - 2, -8, 2);
        sqLine(dc, cx, cy, k, -sw, -26, -sw + 2, -8, 2);
        dc.setColor(SQ_GOLD, Graphics.COLOR_TRANSPARENT);
        sqCirc(dc, cx, cy, k, 4, -16, 3);
    }

    // Stripe from look 2
    if (look >= 2) {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        sqLine(dc, cx, cy, k, -sw + 3, -19, sw - 3, -19, 3);
    }

    // Abs for the more built stages or looks
    if (stage >= 2 || look >= 2) {
        dc.setColor(SQ_SKIN_SHADE, Graphics.COLOR_TRANSPARENT);
        sqRect(dc, cx, cy, k, -5, -12, 4, 3);
        sqRect(dc, cx, cy, k, 1, -12, 4, 3);
        sqRect(dc, cx, cy, k, -5, -6, 4, 3);
        sqRect(dc, cx, cy, k, 1, -6, 4, 3);
    }

    // Arms: one side curls a dumbbell, then they swap
    var armThick = 5 + stage;
    for (var s2 = -1; s2 <= 1; s2 += 2) {
        var curling = (frame == 0 && s2 == -1) || (frame == 1 && s2 == 1);
        var sx = s2 * (sw - 1);
        var ex = s2 * (sw + 3);
        var ey = -4;
        var hx = curling ? s2 * (sw + 1) : s2 * (sw + 4);
        var hy = curling ? -18 : 12;
        var bx = (sx + ex) / 2 + s2 * 2;
        var by = (-24 + ey) / 2;

        dc.setColor(SQ_SKIN, Graphics.COLOR_TRANSPARENT);
        sqLine(dc, cx, cy, k, sx, -24, ex, ey, armThick);
        sqLine(dc, cx, cy, k, ex, ey, hx, hy, armThick - 1);

        // Bicep bulge, bigger when curling
        sqCirc(dc, cx, cy, k, bx, by, 3 + stage + (curling ? 2 : 0));

        // Tattoo from look 3
        if (look >= 3) {
            dc.setColor(SQ_TATTOO, Graphics.COLOR_TRANSPARENT);
            sqCirc(dc, cx, cy, k, bx, by + 2, 2);
        }

        // Hand
        dc.setColor(SQ_SKIN, Graphics.COLOR_TRANSPARENT);
        sqCirc(dc, cx, cy, k, hx, hy, 3);

        // Wristband from look 1
        if (look >= 1) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            sqRect(dc, cx, cy, k, hx - 3, hy - 5, 6, 2);
        }

        if (curling) {
            dc.setColor(SQ_WEIGHT, Graphics.COLOR_TRANSPARENT);
            sqRect(dc, cx, cy, k, hx - 6, hy - 2, 12, 3);
        }
    }
    dc.setPenWidth(1);

    // Neck
    dc.setColor(SQ_SKIN, Graphics.COLOR_TRANSPARENT);
    sqRect(dc, cx, cy, k, -4, -30, 8, 6);

    // Head: hair behind, face in front
    dc.setColor(SQ_HAIR, Graphics.COLOR_TRANSPARENT);
    sqCirc(dc, cx, cy, k, 0, -43, 11);
    if (look >= 2) {
        sqPoly(dc, cx, cy, k, [[-10, -46], [-7, -58], [-3, -48], [0, -60], [3, -48], [7, -58], [10, -46]]);
    }
    dc.setColor(SQ_SKIN, Graphics.COLOR_TRANSPARENT);
    sqCirc(dc, cx, cy, k, 0, -38, 10);

    // Headphones from look 3
    if (look >= 3) {
        dc.setColor(SQ_HEADPHONES, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(sqPen(2, k));
        dc.drawArc(cx, cy + sqP(-40, k), sqP(13, k), Graphics.ARC_COUNTER_CLOCKWISE, 0, 180);
        dc.setPenWidth(1);
        sqCirc(dc, cx, cy, k, -13, -38, 3);
        sqCirc(dc, cx, cy, k, 13, -38, 3);
    }

    // Headband from stage 1
    if (stage >= 1 || look == 1) {
        dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
        sqRect(dc, cx, cy, k, -10, -45, 20, 4);
    }

    // Crown at the top stage or the Legend look
    if (stage >= 3 || look >= 5) {
        dc.setColor(SQ_GOLD, Graphics.COLOR_TRANSPARENT);
        sqPoly(dc, cx, cy, k, [[-12, -52], [-12, -62], [-6, -56], [0, -64], [6, -56], [12, -62], [12, -52]]);
    }
}
