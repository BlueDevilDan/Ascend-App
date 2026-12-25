import Toybox.Application;
import Toybox.WatchUi;

class StepQuestApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    // First open shows the goals to pick. After that the app opens on the
    // quest screen. Existing quests count as set up.
    function getInitialView() {
        var done = Application.Storage.getValue("setupDone");
        var started = Application.Storage.getValue("startDay");
        if (done == 1 || started != null) {
            var q = new StepQuestView();
            return [q, new StepQuestDelegate(q)];
        }
        return [new GoalsMenu(), new GoalsMenuDelegate()];
    }
}

function getApp() as StepQuestApp {
    return Application.getApp() as StepQuestApp;
}
