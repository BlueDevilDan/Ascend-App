import Toybox.Application;
import Toybox.Lang;
import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

const DURATIONS = [10, 30, 90, 180, 365];
const DURATION_LABELS = [
    "10-day challenge",
    "1-month challenge",
    "3-month challenge",
    "6-month challenge",
    "1-year challenge"
];
// How often steps and goals refresh while the app is open (milliseconds).
const REFRESH_MS = 10000;
// How often the workout animation flips frames (milliseconds).
const ANIM_MS = 600;

class StepQuestView extends WatchUi.View {

    // Setup rows: 0 is the theme, 1 to 5 are the challenge lengths.
    var mSelected = 0;
    var mActive = false;
    var mTimer = null;
    var mSteps = 0;
    var mFrame = 0;
    var mTicks = 0;

    function initialize() {
        View.initialize();
        loadQuest();
    }

    function loadQuest() {
        var start = Application.Storage.getValue("startDay");
        mActive = (start != null);
        // Quest is over once the last day has passed. Checked here so this
        // file doesn't depend on a helper from another file.
        if (mActive) {
            var startDay = sqGetInt("startDay", -1);
            var dur = DURATIONS[sqGetInt("durationIndex", 0)];
            if (startDay >= 0 && sqTodayNumber() - startDay + 1 > dur) {
                Application.Storage.setValue("reportDue", 1);
            }
        }
    }

    function onShow() {
        loadQuest();
        if (sqGetInt("reportDue", 0) == 1) {
            var r = new QuestReportView();
            WatchUi.pushView(r, new QuestReportDelegate(r), WatchUi.SLIDE_UP);
        }
        refreshSteps();
        // Quietly sync with friends when the app opens. Returning from a menu
        // within a minute doesn't sync again.
        var now = Time.now().value();
        if (now - sqGetInt("openSyncAt", 0) > 60) {
            Application.Storage.setValue("openSyncAt", now);
            new SQFriendsService(:sync, null).doOpenSync();
        }
        mTimer = new Timer.Timer();
        mTimer.start(method(:onTick), ANIM_MS, true);
        WatchUi.requestUpdate();
    }

    function onHide() {
        if (mTimer != null) {
            mTimer.stop();
            mTimer = null;
        }
    }

    // Runs every ANIM_MS: flips the animation frame, and refreshes every
    // REFRESH_MS.
    function onTick() as Void {
        mFrame = 1 - mFrame;
        mTicks += ANIM_MS;
        if (mTicks >= REFRESH_MS) {
            mTicks = 0;
            refreshSteps();
        }
        WatchUi.requestUpdate();
    }

    // Reads today's steps, credits coins, checks every goal, and vibrates
    // if something new was reached.
    function refreshSteps() as Void {
        var info = ActivityMonitor.getInfo();
        mSteps = (info.steps != null) ? info.steps : 0;
        sqCreditSteps(mSteps);
        // Once a day, back up progress if backup is on.
        if (sqBackupOn() && sqGetInt("backupDay", -1) != sqTodayNumber()) {
            new SQBackupService().doSave(false);
        }
        if (sqEvaluate()) {
            sqVibrate();
        }
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        var w = dc.getWidth();
        var h = dc.getHeight();

        if (mActive) {
            drawActive(dc, w, h);
        } else {
            drawSetup(dc, w, h);
        }
    }

    // Setup: pick a theme and a length, then start.
    function drawSetup(dc as Graphics.Dc, w as Lang.Number, h as Lang.Number) as Void {
        var theme = sqTheme();
        var title = (theme == 0) ? "New Year Quest" : "Quest";
        var sub = (theme == 0)
            ? sqDaysToNewYear().toNumber().toString() + " days to Jan 1"
            : "Pick a challenge";

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, yAt(h, 0.12), Graphics.FONT_SMALL, title,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, yAt(h, 0.2), Graphics.FONT_TINY, sub,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        var themeLabel = (theme == 0) ? "Theme: New Year" : "Theme: Any time";
        var themeColor = (mSelected == 0) ? Graphics.COLOR_GREEN : Graphics.COLOR_LT_GRAY;
        dc.setColor(themeColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, yAt(h, 0.3), sqRowFont(w), themeLabel,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        for (var i = 0; i < DURATION_LABELS.size(); i++) {
            var color = (mSelected == i + 1) ? Graphics.COLOR_GREEN : Graphics.COLOR_LT_GRAY;
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, yAt(h, 0.41 + i * 0.11), sqRowFont(w),
                DURATION_LABELS[i], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // Active screen: day, avatar, steps, goals met, and a motivational line.
    function drawActive(dc as Graphics.Dc, w as Lang.Number, h as Lang.Number) as Void {
        var start = sqGetInt("startDay", 0);
        var dur = DURATIONS[sqGetInt("durationIndex", 0)];

        var day = sqTodayNumber() - start + 1;
        if (day < 1) { day = 1; }
        if (day > dur) { day = dur; }

        var level = sqLevel(sqGetInt("xp", 0));
        var stage = sqStage(level);
        var look = sqGetInt("look", 0);
        var streak = sqCurrentStreak();
        var counts = sqCounts();
        var en = counts[0] as Lang.Number;
        var metCount = counts[1] as Lang.Number;

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, yAt(h, 0.14), Graphics.FONT_TINY,
            "Day " + day.toString() + " of " + dur.toString() + "  Lv " + level.toString(),
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        sqDrawPerson(dc, w / 2, yAt(h, 0.38), sqScale(h), stage, mFrame, look);

        dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, yAt(h, 0.61), Graphics.FONT_NUMBER_MEDIUM,
            mSteps.toString(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        var status;
        if (en == 0) {
            status = "No goals on";
        } else if (metCount == en) {
            status = "All goals done!";
        } else {
            status = metCount.toString() + "/" + en.toString() + " goals";
        }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, yAt(h, 0.74), sqRowFont(w), status,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        var nudge = Application.Storage.getValue(SQ_KEY_NUDGE);
        if (nudge instanceof Lang.String) {
            // An unread nudge from a friend takes the place of the motivational
            // line. It stays until the main menu is opened.
            var nudgeLines = sqWrapText(nudge, 18);
            dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
            for (var i = 0; i < nudgeLines.size() && i < 2; i++) {
                dc.drawText(w / 2, yAt(h, 0.84 + i * 0.08), Graphics.FONT_TINY,
                    nudgeLines[i] as Lang.String,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            }
        } else {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, yAt(h, 0.85), Graphics.FONT_TINY,
                sqMessage(en, metCount, streak),
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    function yAt(h as Lang.Number, fraction as Lang.Float) as Lang.Number {
        return (h * fraction).toNumber();
    }

    // Up/down moves through the setup rows.
    function move(delta as Lang.Number) as Void {
        if (!mActive) {
            var size = DURATION_LABELS.size() + 1;
            mSelected = (mSelected + delta + size) % size;
            WatchUi.requestUpdate();
        }
    }

    // Setup: select on the theme row switches the theme. On a length row it
    // starts the quest. Active: select opens the check-in screen.
    function selectPressed() as Void {
        if (!mActive) {
            if (mSelected == 0) {
                Application.Storage.setValue("theme", 1 - sqTheme());
                WatchUi.requestUpdate();
                return;
            }
            Application.Storage.setValue("startDay", sqTodayNumber());
            Application.Storage.setValue("durationIndex", mSelected - 1);
            sqResetProgress();
            loadQuest();
            refreshSteps();
            WatchUi.requestUpdate();
        } else {
            // Opening the menu counts as having seen the nudge.
            Application.Storage.deleteValue(SQ_KEY_NUDGE);
            var m = new MainMenu();
            WatchUi.pushView(m, new MainMenuDelegate(), WatchUi.SLIDE_UP);
        }
    }
}
