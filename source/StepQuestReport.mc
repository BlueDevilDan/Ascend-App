import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Ends the quest: counts it, clears the quest (coins and looks are kept),
// and saves to the cloud if backup is on.
function sqFinishQuest() as Void {
    Application.Storage.setValue("questsDone", sqGetInt("questsDone", 0) + 1);
    Application.Storage.setValue("reportDue", 0);
    sqClearAll();
    new SQBackupService().doSave(false);
}

// Shown once when the quest's last day has passed.
class QuestReportView extends WatchUi.View {
    var mDur;
    var mDays;
    var mBest;
    var mXp;
    var mStage;
    var mDone;

    function initialize() {
        View.initialize();
        mDur = DURATIONS[sqGetInt("durationIndex", 0)];
        mDays = sqGetInt("questDays", 0);
        mBest = sqGetInt("questBest", 0);
        mXp = sqGetInt("xp", 0);
        mStage = sqStage(sqLevel(mXp));
        mDone = sqGetInt("questsDone", 0);
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();

        sqCenter(dc, w, (h * 0.12).toNumber(), Graphics.FONT_SMALL, "Quest complete", Graphics.COLOR_GREEN);
        sqCenter(dc, w, (h * 0.27).toNumber(), Graphics.FONT_TINY,
            mDays.toString() + " of " + mDur.toString() + " days", Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.39).toNumber(), Graphics.FONT_TINY,
            "Best streak " + mBest.toString(), Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.51).toNumber(), Graphics.FONT_TINY,
            mXp.toString() + " XP earned", Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.63).toNumber(), Graphics.FONT_TINY,
            "Reached " + SQ_STAGE_NAMES[mStage], Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.78).toNumber(), Graphics.FONT_TINY,
            "Quests finished: " + (mDone + 1).toString(), Graphics.COLOR_LT_GRAY);
        sqCenter(dc, w, (h * 0.88).toNumber(), Graphics.FONT_TINY, "Select: new quest", Graphics.COLOR_LT_GRAY);
    }

    function pressSelect() as Void {
        sqFinishQuest();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

class QuestReportDelegate extends WatchUi.BehaviorDelegate {
    var mView;

    function initialize(view) {
        BehaviorDelegate.initialize();
        mView = view;
    }

    function onSelect() {
        mView.pressSelect();
        return true;
    }
}
