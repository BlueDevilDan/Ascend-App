import Toybox.Graphics;
import Toybox.Lang;

// Layout helpers so the same screens fit every supported watch. Sizes are
// based on the screen height and width, and the numbers were tuned on the
// 240px Forerunner 245, so that watch looks the same as before.

// Scale for the workout figure. 0.6 at 240px, so the figure takes the same
// share of the screen on any size.
function sqScale(h as Lang.Number) as Lang.Float {
    return h * 0.0025;
}

// True for the smallest round screens (about 208 to 230px), where the larger
// fonts would crowd or run past the edge.
function sqSmallScreen(w as Lang.Number) {
    return w < 230;
}

// Font for list rows and status lines: smaller on the small screens.
function sqRowFont(w as Lang.Number) {
    if (sqSmallScreen(w)) {
        return Graphics.FONT_TINY;
    }
    return Graphics.FONT_SMALL;
}
