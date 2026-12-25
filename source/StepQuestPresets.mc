import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Premade goal sets. Each list has one target per goal id (see
// StepQuestGoals.mc): the eight daily goals, then weekly steps, weekly
// minutes and weekly miles. -1 means the goal is off. Presets leave the
// weekly goals off.
const SQ_PRESET_NAMES = ["Live healthier", "Get stronger", "Marathon", "75 Hard"];
const SQ_PRESET_NOTES = ["Steps, sleep, water", "Active min, sleep", "Miles and steps", "Two workouts, water"];
const SQ_PRESETS = [
    [8000, 30, 7, -1, 8, 1, 1, 1, -1, -1, -1],
    [8000, 45, 8, -1, 8, -1, 1, -1, -1, -1, -1],
    [12000, 60, 8, 5, 8, -1, 1, -1, -1, -1, -1],
    [-1, 90, -1, -1, 16, 5, -1, -1, -1, -1, -1]
];

// Copies a preset into the saved goals.
function sqApplyPreset(p as Lang.Number) as Void {
    Application.Storage.setValue("targets", sqCopy(SQ_PRESETS[p]));
}

// Menu of premade sets. Selecting one applies it and shows the goals list.
class PresetMenu extends WatchUi.Menu2 {
    function initialize() {
        Menu2.initialize({:title => "Presets"});
        for (var i = 0; i < SQ_PRESET_NAMES.size(); i++) {
            addItem(new WatchUi.MenuItem(SQ_PRESET_NAMES[i], SQ_PRESET_NOTES[i], i, {}));
        }
    }
}

class PresetMenuDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        var p = item.getId() as Lang.Number;
        if (sqLocked()) {
            sqMessageView("Locked in until streak ends");
            return;
        }
        sqApplyPreset(p);
        WatchUi.switchToView(new GoalsMenu(), new GoalsMenuDelegate(), WatchUi.SLIDE_LEFT);
    }
}
