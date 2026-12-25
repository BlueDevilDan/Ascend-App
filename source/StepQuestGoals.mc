import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Goal catalog. Index is the goal id.
// 0 Steps, 1 Active minutes, 2 Sleep (morning check-in),
// 3 Miles, 4 Water, 5 Reading, 6 Stretching, 7 Meditation.
// 8 Weekly steps, 9 Weekly active minutes, 10 Weekly miles.
// Ids 0 to 7 are daily goals. Ids 8 to 10 are weekly totals from the watch's
// own activity data. They don't count toward the daily streak.
const SQ_DAILY_COUNT = 8;
const SQ_GOAL_COUNT = 11;
const SQ_GOAL_NAMES = ["Steps", "Active minutes", "Sleep", "Miles", "Water", "Reading", "Stretching", "Meditation",
    "Weekly steps", "Weekly minutes", "Weekly miles"];
const SQ_GOAL_UNITS = ["steps", "min", "hrs", "mi", "glasses", "times", "times", "times", "steps", "min", "mi"];
// Targets for a new quest: -1 means the goal is off.
const SQ_GOAL_START = [10000, 30, 8, -1, -1, -1, -1, -1, -1, -1, -1];
// Default target when a goal is switched on.
const SQ_GOAL_DEFAULT = [10000, 30, 8, 2, 8, 1, 1, 1, 70000, 150, 15];
// How much each up/down press changes the target.
const SQ_GOAL_STEP = [500, 5, 1, 1, 1, 1, 1, 1, 5000, 10, 1];
const SQ_GOAL_MIN = [1000, 5, 4, 1, 1, 1, 1, 1, 10000, 30, 1];
const SQ_GOAL_MAX = [30000, 240, 12, 50, 20, 5, 5, 5, 250000, 1000, 200];
// Goals logged by hand on the check-in screen.
const SQ_CHECKIN_GOALS = [2, 4, 5, 6, 7];

function sqCopy(src as Lang.Array) as Lang.Array {
    var out = new [src.size()];
    for (var i = 0; i < src.size(); i++) {
        out[i] = src[i];
    }
    return out;
}

// Lists saved before the weekly goals existed are padded to the full goal
// count with the fill value (-1 = off for targets, 0 for check-ins).
function sqPadToCount(list as Lang.Array, fill as Lang.Number) as Lang.Array {
    if (list.size() >= SQ_GOAL_COUNT) {
        return list;
    }
    var out = new [SQ_GOAL_COUNT];
    for (var i = 0; i < SQ_GOAL_COUNT; i++) {
        out[i] = (i < list.size()) ? list[i] : fill;
    }
    return out;
}

function sqTargets() as Lang.Array {
    var t = Application.Storage.getValue("targets");
    return (t != null) ? sqPadToCount(t as Lang.Array, -1) : SQ_GOAL_START;
}

function sqTargetAt(i as Lang.Number) as Lang.Number {
    return sqTargets()[i] as Lang.Number;
}

function sqIsOn(i as Lang.Number) as Lang.Boolean {
    return sqTargetAt(i) >= 0;
}

function sqSetTarget(i as Lang.Number, v as Lang.Number) as Void {
    var t = sqCopy(sqTargets());
    t[i] = v;
    Application.Storage.setValue("targets", t);
}

function sqEnabledCount() as Lang.Number {
    var n = 0;
    for (var i = 0; i < SQ_GOAL_COUNT; i++) {
        if (sqIsOn(i)) { n++; }
    }
    return n;
}

// Today's hand-logged check-in values, one slot per goal id.
function sqChecks() as Lang.Array {
    var c = Application.Storage.getValue("checks");
    return (c != null) ? sqPadToCount(c as Lang.Array, 0) : sqPadToCount([], 0);
}

function sqCheckAt(i as Lang.Number) as Lang.Number {
    return sqChecks()[i] as Lang.Number;
}

function sqSetCheck(i as Lang.Number, v as Lang.Number) as Void {
    var c = sqCopy(sqChecks());
    c[i] = v;
    Application.Storage.setValue("checks", c);
}

// Short popup message. Select or Back closes it.
class MessageView extends WatchUi.View {
    var mText;

    function initialize(text as Lang.String) {
        View.initialize();
        mText = text;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();
        // Long messages, such as incoming nudges, wrap onto several lines so
        // they stay inside the round screen.
        var lines = sqWrapText(mText, 18);
        var top = h * 0.5 - (lines.size() - 1) * 0.05 * h;
        for (var i = 0; i < lines.size(); i++) {
            var y = (top + i * 0.1 * h).toNumber();
            dc.drawText(w / 2, y, Graphics.FONT_TINY, lines[i] as Lang.String,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }
}

// Splits text on spaces into lines of about maxChars characters. A single
// word longer than that gets a line to itself.
function sqWrapText(text as Lang.String, maxChars as Lang.Number) as Lang.Array {
    var words = [];
    var wordz = "";
    for (var k = 0; k < text.length(); k++) {
        var ch = text.substring(k, k + 1) as Lang.String;
        if (ch.equals(" ")) {
            if (wordz.length() > 0) {
                words.add(wordz);
                wordz = "";
            }
        } else {
            wordz = wordz + ch;
        }
    }
    if (wordz.length() > 0) {
        words.add(wordz);
    }
    var lines = [];
    var line = "";
    for (var i = 0; i < words.size(); i++) {
        var word = words[i] as Lang.String;
        var candidate = (line.length() == 0) ? word : line + " " + word;
        if (candidate.length() > maxChars && line.length() > 0) {
            lines.add(line);
            line = word;
        } else {
            line = candidate;
        }
    }
    if (line.length() > 0) {
        lines.add(line);
    }
    return lines;
}

class MessageDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onSelect() {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }
}

function sqMessageView(text as Lang.String) as Void {
    WatchUi.pushView(new MessageView(text), new MessageDelegate(), WatchUi.SLIDE_UP);
}
