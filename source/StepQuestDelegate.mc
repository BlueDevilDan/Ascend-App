import Toybox.WatchUi;

class StepQuestDelegate extends WatchUi.BehaviorDelegate {

    var mView;

    function initialize(view) {
        BehaviorDelegate.initialize();
        mView = view;
    }

    function onPreviousPage() {
        mView.move(-1);
        return true;
    }

    function onNextPage() {
        mView.move(1);
        return true;
    }

    function onSelect() {
        mView.selectPressed();
        return true;
    }

    // The menu button opens the main menu.
    function onMenu() {
        WatchUi.pushView(new MainMenu(), new MainMenuDelegate(), WatchUi.SLIDE_UP);
        return true;
    }
}
