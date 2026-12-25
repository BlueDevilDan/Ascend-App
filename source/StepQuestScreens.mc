import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

// ---------- Helpers ----------

function sqCenter(dc as Graphics.Dc, w as Lang.Number, y as Lang.Number, font, text as Lang.String, color as Lang.Number) as Void {
    dc.setColor(color, Graphics.COLOR_TRANSPARENT);
    dc.drawText(w / 2, y, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
}

// Returns to the Goals screen, which is the root of the app. Replacing the
// view keeps the stack clean, so the list always shows current values.
function sqBackToGoals() as Void {
    WatchUi.switchToView(new GoalsMenu(), new GoalsMenuDelegate(), WatchUi.SLIDE_RIGHT);
}

// Forwards select presses to a simple screen.
class ScreenDelegate extends WatchUi.BehaviorDelegate {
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

// ---------- Goals (app root) ----------

// Lists every goal with its state. Select on a goal turns it on if it's
// off, then opens its number editor. Select on an on goal opens the editor.
class GoalsMenu extends WatchUi.Menu2 {
    function initialize() {
        sqBackgroundRefresh();
        Menu2.initialize({:title => "Goals"});
        for (var i = 0; i < SQ_GOAL_COUNT; i++) {
            var sub = sqIsOn(i) ? (sqTargetAt(i).toString() + " " + SQ_GOAL_UNITS[i]) : "Off";
            addItem(new WatchUi.MenuItem(SQ_GOAL_NAMES[i], sub, i, {}));
        }
        var lockLabel = sqLocked() ? "Locked in" : "Lock in goals";
        var lockSub = sqLocked() ? "Goals can't be turned off" : "Confirm and lock";
        addItem(new WatchUi.MenuItem(lockLabel, lockSub, :lock, {}));
        addItem(new WatchUi.MenuItem("Presets", "Premade goal sets", :presets, {}));
        if (Application.Storage.getValue("setupDone") != 1) {
            addItem(new WatchUi.MenuItem("Restore backup", "Use your backup code", :restore, {}));
            addItem(new WatchUi.MenuItem("Start quest", null, :start, {}));
        }
    }
}

class GoalsMenuDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        var id = item.getId();
        if (id == :restore) {
            new SQBackupService().doRestore();
            return;
        }
        if (id == :lock) {
            if (sqLocked()) {
                sqMessageView("Already locked in");
            } else if (sqEnabledCount() == 0) {
                sqMessageView("Turn on a goal first");
            } else {
                WatchUi.pushView(new GoalsConfirmMenu(), new GoalsConfirmDelegate(), WatchUi.SLIDE_LEFT);
            }
            return;
        }
        if (id == :presets) {
            WatchUi.pushView(new PresetMenu(), new PresetMenuDelegate(), WatchUi.SLIDE_LEFT);
            return;
        }
        if (id == :start) {
            // Setup is done: open the quest screen.
            Application.Storage.setValue("setupDone", 1);
            var q = new StepQuestView();
            WatchUi.switchToView(q, new StepQuestDelegate(q), WatchUi.SLIDE_LEFT);
            return;
        }

        var i = id as Lang.Number;
        if (!sqIsOn(i)) {
            sqSetTarget(i, SQ_GOAL_DEFAULT[i]);
        }
        var t = new TargetEditView(i);
        WatchUi.switchToView(t, new TargetEditDelegate(t), WatchUi.SLIDE_LEFT);
    }
}

// Up and down change the number. Select saves. Menu turns the goal off.
// Back cancels, and the goal keeps its current value.
class TargetEditView extends WatchUi.View {
    var mGoal;
    var mValue;

    function initialize(goal as Lang.Number) {
        View.initialize();
        mGoal = goal;
        mValue = sqTargetAt(goal);
    }

    // Going down past the minimum turns the goal off, so a goal can be
    // removed without the menu button. A locked goal stops at its minimum.
    function change(dir as Lang.Number) as Void {
        if (mValue < 0) {
            if (dir > 0) { mValue = SQ_GOAL_MIN[mGoal]; }
            WatchUi.requestUpdate();
            return;
        }
        var v = mValue + dir * SQ_GOAL_STEP[mGoal];
        if (v < SQ_GOAL_MIN[mGoal]) {
            mValue = (dir < 0 && !sqLocked()) ? -1 : SQ_GOAL_MIN[mGoal];
        } else if (v > SQ_GOAL_MAX[mGoal]) {
            mValue = SQ_GOAL_MAX[mGoal];
        } else {
            mValue = v;
        }
        WatchUi.requestUpdate();
    }

    function save() as Void {
        sqSetTarget(mGoal, mValue);
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();

        sqCenter(dc, w, (h * 0.2).toNumber(), Graphics.FONT_SMALL, SQ_GOAL_NAMES[mGoal], Graphics.COLOR_WHITE);
        var shown = (mValue < 0) ? "Off" : mValue.toString();
        sqCenter(dc, w, (h * 0.48).toNumber(), Graphics.FONT_NUMBER_MEDIUM, shown, Graphics.COLOR_GREEN);
        sqCenter(dc, w, (h * 0.66).toNumber(), Graphics.FONT_TINY, SQ_GOAL_UNITS[mGoal], Graphics.COLOR_LT_GRAY);
        sqCenter(dc, w, (h * 0.78).toNumber(), Graphics.FONT_TINY, "Up/Down: change", Graphics.COLOR_LT_GRAY);
        sqCenter(dc, w, (h * 0.87).toNumber(), Graphics.FONT_TINY, "Select: save", Graphics.COLOR_LT_GRAY);
    }
}

class TargetEditDelegate extends WatchUi.BehaviorDelegate {
    var mView;

    function initialize(view) {
        BehaviorDelegate.initialize();
        mView = view;
    }

    function onPreviousPage() {
        mView.change(1);
        return true;
    }

    function onNextPage() {
        mView.change(-1);
        return true;
    }

    function onSelect() {
        mView.save();
        sqBackToGoals();
        return true;
    }

    function onMenu() {
        if (sqLocked()) {
            sqMessageView("Locked in until streak ends");
        } else {
            sqSetTarget(mView.mGoal, -1);
            sqBackToGoals();
        }
        return true;
    }

    function onBack() {
        sqBackToGoals();
        return true;
    }
}

// ---------- Main menu ----------

class MainMenu extends WatchUi.Menu2 {
    function initialize() {
        Menu2.initialize({:title => "Ascend"});
        addItem(new WatchUi.MenuItem("Daily Check-ins", null, :checkins, {}));
        addItem(new WatchUi.MenuItem("Motivator", null, :motivator, {}));
        addItem(new WatchUi.MenuItem("Friends", null, :friends, {}));
        addItem(new WatchUi.MenuItem("My Streak", null, :streak, {}));
        addItem(new WatchUi.MenuItem("Shop", null, :shop, {}));
        addItem(new WatchUi.MenuItem("Avatar Progress", null, :avatar, {}));
        addItem(new WatchUi.MenuItem("Goals", null, :goals, {}));
        addItem(new WatchUi.MenuItem("Backup", "Save to the cloud", :backup, {}));
        addItem(new WatchUi.MenuItem("Restart Quest", null, :restart, {}));
    }
}

class MainMenuDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        var id = item.getId();

        if (id == :goals) {
            WatchUi.pushView(new GoalsMenu(), new GoalsMenuDelegate(), WatchUi.SLIDE_LEFT);
            return;
        }
        if (id == :backup) {
            WatchUi.pushView(new BackupMenu(), new BackupMenuDelegate(), WatchUi.SLIDE_LEFT);
            return;
        }
        if (id == :checkins) {
            var c = new CheckInView();
            WatchUi.pushView(c, new CheckInDelegate(c), WatchUi.SLIDE_LEFT);
            return;
        }
        if (id == :restart) {
            sqClearAll();
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            return;
        }
        if (id == :shop) {
            var shop = new ShopView();
            WatchUi.pushView(shop, new ShopDelegate(shop), WatchUi.SLIDE_LEFT);
            return;
        }

        if (id == :friends) {
            WatchUi.pushView(new FriendsMenu(), new FriendsMenuDelegate(), WatchUi.SLIDE_LEFT);
            return;
        }

        var view = null;
        if (id == :avatar) {
            view = new AvatarView();
        } else if (id == :streak) {
            view = new StreakView();
        } else if (id == :motivator) {
            view = new MotivatorView();
        }
        if (view != null) {
            WatchUi.pushView(view, new ScreenDelegate(view), WatchUi.SLIDE_LEFT);
        }
    }
}

// ---------- Confirm goals ----------

// Lists the goals that are on and asks whether to lock them in.
class GoalsConfirmMenu extends WatchUi.Menu2 {
    function initialize() {
        Menu2.initialize({:title => "Lock these in?"});
        for (var i = 0; i < SQ_GOAL_COUNT; i++) {
            if (sqIsOn(i)) {
                var sub = sqTargetAt(i).toString() + " " + SQ_GOAL_UNITS[i];
                addItem(new WatchUi.MenuItem(SQ_GOAL_NAMES[i], sub, i, {}));
            }
        }
        addItem(new WatchUi.MenuItem("Yes", "Continue", :yes, {}));
        addItem(new WatchUi.MenuItem("Not yet", null, :no, {}));
    }
}

class GoalsConfirmDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        var id = item.getId();
        if (id == :yes) {
            var note = new LockInNoteView();
            WatchUi.switchToView(note, new ScreenDelegate(note), WatchUi.SLIDE_LEFT);
        } else if (id == :no) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
        // Goal rows do nothing when selected.
    }
}

// ---------- Lock-in ----------

// Explains what locking in means. Select goes on to the confirm menu.
class LockInNoteView extends WatchUi.View {
    function initialize() {
        View.initialize();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();

        sqCenter(dc, w, (h * 0.16).toNumber(), Graphics.FONT_SMALL, "Lock in goals", Graphics.COLOR_GREEN);
        sqCenter(dc, w, (h * 0.34).toNumber(), Graphics.FONT_TINY, "Locked goals can't be", Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.44).toNumber(), Graphics.FONT_TINY, "turned off until your", Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.54).toNumber(), Graphics.FONT_TINY, "streak ends.", Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.66).toNumber(), Graphics.FONT_TINY, "Finished goals earn", Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.76).toNumber(), Graphics.FONT_TINY, "double XP.", Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.88).toNumber(), Graphics.FONT_TINY, "Select: continue", Graphics.COLOR_LT_GRAY);
    }

    function pressSelect() as Void {
        WatchUi.switchToView(new LockInConfirmMenu(), new LockInConfirmDelegate(), WatchUi.SLIDE_LEFT);
    }
}

class LockInConfirmMenu extends WatchUi.Menu2 {
    function initialize() {
        Menu2.initialize({:title => "Lock in?"});
        addItem(new WatchUi.MenuItem("Lock in", "Double XP", :confirm, {}));
        addItem(new WatchUi.MenuItem("Cancel", null, :cancel, {}));
    }
}

class LockInConfirmDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        if (item.getId() == :confirm) {
            Application.Storage.setValue("locked", 1);
            WatchUi.switchToView(new GoalsMenu(), new GoalsMenuDelegate(), WatchUi.SLIDE_DOWN);
            sqMessageView("Locked in: double XP");
        } else {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
    }
}

// ---------- Check-ins ----------

// Logs the hand-tracked goals for today. Up and down change the value of
// the highlighted row. Select moves to the next row.
class CheckInView extends WatchUi.View {
    var mRow = 0;

    function initialize() {
        View.initialize();
    }

    // Goal ids that are on and hand-logged.
    function rowGoals() as Lang.Array {
        var n = 0;
        for (var k = 0; k < SQ_CHECKIN_GOALS.size(); k++) {
            if (sqIsOn(SQ_CHECKIN_GOALS[k])) { n++; }
        }
        var out = new [n];
        var j = 0;
        for (var k2 = 0; k2 < SQ_CHECKIN_GOALS.size(); k2++) {
            if (sqIsOn(SQ_CHECKIN_GOALS[k2])) {
                out[j] = SQ_CHECKIN_GOALS[k2];
                j++;
            }
        }
        return out;
    }

    function change(dir as Lang.Number) as Void {
        var rows = rowGoals();
        if (rows.size() == 0) { return; }
        if (mRow >= rows.size()) { mRow = 0; }

        var i = rows[mRow] as Lang.Number;
        var v = sqCheckAt(i) + dir * SQ_GOAL_STEP[i];
        if (v < 0) { v = 0; }
        if (v > SQ_GOAL_MAX[i]) { v = SQ_GOAL_MAX[i]; }
        sqSetCheck(i, v);
        if (sqEvaluate()) {
            sqVibrate();
        }
        WatchUi.requestUpdate();
    }

    function next() as Void {
        var size = rowGoals().size();
        if (size > 0) {
            mRow = (mRow + 1) % size;
        }
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();

        sqCenter(dc, w, (h * 0.14).toNumber(), Graphics.FONT_SMALL, "Check-ins", Graphics.COLOR_WHITE);

        var rows = rowGoals();
        if (rows.size() == 0) {
            sqCenter(dc, w, (h * 0.45).toNumber(), Graphics.FONT_TINY, "No check-ins on", Graphics.COLOR_LT_GRAY);
            sqCenter(dc, w, (h * 0.6).toNumber(), Graphics.FONT_TINY, "Turn them on in Goals", Graphics.COLOR_LT_GRAY);
            return;
        }

        for (var r = 0; r < rows.size() && r < 5; r++) {
            var i = rows[r] as Lang.Number;
            var prefix = (r == mRow) ? "> " : "";
            var line = prefix + SQ_GOAL_NAMES[i] + ": " + sqCheckAt(i).toString() + "/" +
                sqTargetAt(i).toString() + " " + SQ_GOAL_UNITS[i];
            var color = (r == mRow) ? Graphics.COLOR_GREEN : Graphics.COLOR_WHITE;
            sqCenter(dc, w, (h * (0.27 + r * 0.1)).toNumber(), Graphics.FONT_TINY, line, color);
        }

        sqCenter(dc, w, (h * 0.78).toNumber(), Graphics.FONT_TINY, "Up/Down: change", Graphics.COLOR_LT_GRAY);
        sqCenter(dc, w, (h * 0.87).toNumber(), Graphics.FONT_TINY, "Select: next row", Graphics.COLOR_LT_GRAY);
    }

    function pressSelect() as Void {
        next();
    }

}

class CheckInDelegate extends WatchUi.BehaviorDelegate {
    var mView;

    function initialize(view) {
        BehaviorDelegate.initialize();
        mView = view;
    }

    function onPreviousPage() {
        mView.change(1);
        return true;
    }

    function onNextPage() {
        mView.change(-1);
        return true;
    }

    function onSelect() {
        mView.next();
        return true;
    }
}

// ---------- Shop ----------

class ShopView extends WatchUi.View {
    var mSel = 0;
    var mMsg = "";

    function initialize() {
        View.initialize();
    }

    function move(delta as Lang.Number) as Void {
        // The last slot after the looks is the streak shield.
        var size = SQ_LOOK_NAMES.size() + 1;
        mSel = (mSel + delta + size) % size;
        mMsg = "";
        WatchUi.requestUpdate();
    }

    // Select equips an owned look, or buys it if you have enough coins.
    function pressSelect() as Void {
        if (mSel == SQ_LOOK_NAMES.size()) {
            if (sqShields() >= SQ_SHIELD_MAX) {
                mMsg = "Holding the most";
            } else if (sqBuyShield()) {
                sqVibrate();
                mMsg = "Shield bought";
            } else {
                mMsg = "Need " + (SQ_SHIELD_COST - sqCoins()).toString() + " more coins";
            }
            WatchUi.requestUpdate();
            return;
        }
        if (sqOwnsLook(mSel)) {
            sqEquipLook(mSel);
            mMsg = "Equipped";
        } else if (sqBuyLook(mSel)) {
            sqEquipLook(mSel);
            sqVibrate();
            mMsg = "Bought and equipped";
        } else {
            mMsg = "Need " + (SQ_LOOK_COSTS[mSel] - sqCoins()).toString() + " more coins";
        }
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();

        var stage = sqStage(sqLevel(sqGetInt("xp", 0)));

        sqCenter(dc, w, (h * 0.14).toNumber(), Graphics.FONT_SMALL, "Shop", Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.24).toNumber(), Graphics.FONT_TINY, "Coins: " + sqCoins().toString(), Graphics.COLOR_GREEN);

        var isShield = (mSel == SQ_LOOK_NAMES.size());
        if (!isShield) {
            sqDrawPerson(dc, w / 2, (h * 0.46).toNumber(), sqScale(h), stage, 0, mSel);
            sqCenter(dc, w, (h * 0.66).toNumber(), Graphics.FONT_SMALL, SQ_LOOK_NAMES[mSel], Graphics.COLOR_WHITE);
        } else {
            sqCenter(dc, w, (h * 0.42).toNumber(), Graphics.FONT_SMALL, "Streak Shield", Graphics.COLOR_WHITE);
            sqCenter(dc, w, (h * 0.52).toNumber(), Graphics.FONT_TINY, "Saves one missed day", Graphics.COLOR_LT_GRAY);
            sqCenter(dc, w, (h * 0.62).toNumber(), Graphics.FONT_TINY,
                "Owned: " + sqShields().toString() + "/" + SQ_SHIELD_MAX.toString(), Graphics.COLOR_WHITE);
        }

        var status;
        if (mMsg.length() > 0) {
            status = mMsg;
        } else if (isShield) {
            status = SQ_SHIELD_COST.toString() + " coins";
        } else if (sqOwnsLook(mSel)) {
            status = (sqGetInt("look", 0) == mSel) ? "Equipped" : "Owned";
        } else {
            status = SQ_LOOK_COSTS[mSel].toString() + " coins";
        }
        sqCenter(dc, w, (h * 0.75).toNumber(), Graphics.FONT_TINY, status, Graphics.COLOR_YELLOW);

        sqCenter(dc, w, (h * 0.85).toNumber(), Graphics.FONT_TINY, "Up/Down browse", Graphics.COLOR_LT_GRAY);
    }
}

class ShopDelegate extends WatchUi.BehaviorDelegate {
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
        mView.pressSelect();
        return true;
    }
}

// ---------- Avatar ----------

class AvatarView extends WatchUi.View {
    var mFrame = 0;
    var mTimer = null;

    function initialize() {
        View.initialize();
    }

    function onShow() {
        mTimer = new Timer.Timer();
        mTimer.start(method(:onTick), 600, true);
    }

    function onHide() {
        if (mTimer != null) {
            mTimer.stop();
            mTimer = null;
        }
    }

    function onTick() as Void {
        mFrame = 1 - mFrame;
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();

        var xp = sqGetInt("xp", 0);
        var stage = sqStage(sqLevel(xp));
        var look = sqGetInt("look", 0);

        sqCenter(dc, w, (h * 0.15).toNumber(), Graphics.FONT_TINY,
            SQ_STAGE_NAMES[stage] + " " + SQ_LOOK_NAMES[look], Graphics.COLOR_GREEN);
        sqDrawPerson(dc, w / 2, (h * 0.5).toNumber(), sqScale(h) * 1.17, stage, mFrame, look);

        var toNext = sqXpToNextStage(xp);
        var line = (toNext < 0) ? "Top stage reached" : toNext.toString() + " XP to next";
        sqCenter(dc, w, (h * 0.8).toNumber(), Graphics.FONT_TINY, line, Graphics.COLOR_WHITE);
    }

    function pressSelect() as Void {
    }
}

// ---------- My streak ----------

class StreakView extends WatchUi.View {
    function initialize() {
        View.initialize();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();

        sqCenter(dc, w, (h * 0.15).toNumber(), Graphics.FONT_SMALL, "My Streak", Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.42).toNumber(), Graphics.FONT_NUMBER_MEDIUM, sqCurrentStreak().toString(), Graphics.COLOR_GREEN);
        sqCenter(dc, w, (h * 0.6).toNumber(), Graphics.FONT_TINY, "days in a row", Graphics.COLOR_LT_GRAY);
        sqCenter(dc, w, (h * 0.78).toNumber(), Graphics.FONT_TINY, "Best: " + sqGetInt("bestStreak", 0).toString() + " days", Graphics.COLOR_WHITE);
    }

    function pressSelect() as Void {
    }
}

// ---------- Friends ----------

// Friends hub: your name and code, adding friends, requests, and friend rows.
// Select a friend row to see their avatar.
class FriendsMenu extends WatchUi.Menu2 {
    function initialize() {
        Menu2.initialize({:title => "Friends"});
        if (sqFriendId() == null) {
            addItem(new WatchUi.MenuItem("Join friends", "Get your code", :join, {}));
            return;
        }
        addItem(new WatchUi.MenuItem("Your name", sqFriendName(), :name, {}));
        addItem(new WatchUi.MenuItem("Your code", sqFriendCode(), :code, {}));
        addItem(new WatchUi.MenuItem("Add friend", "Send a request", :add, {}));
        addItem(new WatchUi.MenuItem("Requests", sqCachedRequests().size().toString() + " waiting", :requests, {}));
        addItem(new WatchUi.MenuItem("Leaderboard", "Weekly steps", :board, {}));
        addItem(new WatchUi.MenuItem("Refresh", "Sync and update", :refresh, {}));

        var rows = sqCachedFriends();
        var sent = sqCachedSent();
        if (rows.size() == 0 && sent.size() == 0) {
            addItem(new WatchUi.MenuItem("No friends yet", null, :none, {}));
        }
        for (var i = 0; i < rows.size(); i++) {
            var r = rows[i] as Lang.Array;
            var sub = (r[2] as Lang.Number).toString() + " days";
            addItem(new WatchUi.MenuItem(r[1] as Lang.String, sub, i, {}));
        }
        // Sent requests use ids 100 and up, so they never clash with friend rows.
        for (var j = 0; j < sent.size(); j++) {
            var s = sent[j] as Lang.Array;
            addItem(new WatchUi.MenuItem(s[1] as Lang.String, "Pending, tap to cancel", 100 + j, {}));
        }
    }
}

class FriendsMenuDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        var id = item.getId();
        if (id instanceof Lang.Number && id >= 100) {
            var sent = sqCachedSent();
            var k = id - 100;
            if (k < sent.size()) {
                var s = sent[k] as Lang.Array;
                var c = new ConfirmMenu("Cancel request?");
                WatchUi.pushView(c, new ConfirmDelegate("cancel", s[0] as Lang.String, s[1] as Lang.String, 1), WatchUi.SLIDE_LEFT);
            }
            return;
        }
        if (id instanceof Lang.Number) {
            var rows = sqCachedFriends();
            if (id < rows.size()) {
                var v = new FriendDetailView(rows[id] as Lang.Array);
                WatchUi.pushView(v, new ScreenDelegate(v), WatchUi.SLIDE_LEFT);
            }
            return;
        }
        if (id == :board) {
            WatchUi.pushView(new LeaderboardMenu(), new LeaderboardDelegate(), WatchUi.SLIDE_LEFT);
            return;
        }
        if (id == :join) {
            new SQFriendsService(:join, null).doJoin();
        } else if (id == :name) {
            var n = new NameEditView();
            WatchUi.pushView(n, new NameEditDelegate(n), WatchUi.SLIDE_LEFT);
        } else if (id == :add) {
            var a = new AddFriendView();
            WatchUi.pushView(a, new AddFriendDelegate(a), WatchUi.SLIDE_LEFT);
        } else if (id == :requests) {
            WatchUi.pushView(new RequestsMenu(), new RequestsMenuDelegate(), WatchUi.SLIDE_LEFT);
        } else if (id == :refresh) {
            new SQFriendsService(:sync, null).doSync(true);
        }
        // :code and :none do nothing when selected.
    }
}

// Enter a 6-digit friend code. Up and down change the digit, select moves on,
// and select on the last digit sends the code.
class AddFriendView extends WatchUi.View {
    var mDigits = [0, 0, 0, 0, 0, 0];
    var mPos = 0;

    function initialize() {
        View.initialize();
    }

    function change(dir as Lang.Number) as Void {
        mDigits[mPos] = (mDigits[mPos] + dir + 10) % 10;
        WatchUi.requestUpdate();
    }

    function next() as Void {
        if (mPos < 5) {
            mPos++;
            WatchUi.requestUpdate();
            return;
        }
        var code = "";
        for (var i = 0; i < 6; i++) {
            code = code + mDigits[i].toString();
        }
        // Close the code entry first. The result shows on the Friends menu.
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        new SQFriendsService(:request, null).doRequest(code);
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();

        sqCenter(dc, w, (h * 0.2).toNumber(), Graphics.FONT_SMALL, "Friend's code", Graphics.COLOR_WHITE);

        // The digit being edited is shown in brackets.
        var line = "";
        for (var i = 0; i < 6; i++) {
            if (i == mPos) {
                line = line + "[" + mDigits[i].toString() + "]";
            } else {
                line = line + " " + mDigits[i].toString() + " ";
            }
        }
        sqCenter(dc, w, (h * 0.48).toNumber(), Graphics.FONT_MEDIUM, line, Graphics.COLOR_GREEN);

        sqCenter(dc, w, (h * 0.78).toNumber(), Graphics.FONT_TINY, "Up/Down: change", Graphics.COLOR_LT_GRAY);
        sqCenter(dc, w, (h * 0.87).toNumber(), Graphics.FONT_TINY, "Select: next digit", Graphics.COLOR_LT_GRAY);
    }
}

class AddFriendDelegate extends WatchUi.BehaviorDelegate {
    var mView;

    function initialize(view) {
        BehaviorDelegate.initialize();
        mView = view;
    }

    function onPreviousPage() {
        mView.change(1);
        return true;
    }

    function onNextPage() {
        mView.change(-1);
        return true;
    }

    function onSelect() {
        mView.next();
        return true;
    }

    // Touch screens: swipe up or down changes the digit, a tap moves on.
    function onSwipe(swipeEvent) {
        var dir = swipeEvent.getDirection();
        if (dir == WatchUi.SWIPE_UP) {
            mView.change(1);
            return true;
        }
        if (dir == WatchUi.SWIPE_DOWN) {
            mView.change(-1);
            return true;
        }
        return false;
    }

    function onTap(clickEvent) {
        mView.next();
        return true;
    }
}

// ---------- Your name ----------

// Letter picker for the name your friends see. Up/Down or swipe changes the
// letter, select or tap moves on, and select on the last slot saves. Menu
// saves early. Trailing spaces are dropped.
class NameEditView extends WatchUi.View {
    var mChars = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
    var mPos = 0;

    function initialize() {
        View.initialize();
    }

    function change(dir as Lang.Number) as Void {
        var n = SQ_NAME_CHARS.length();
        mChars[mPos] = (mChars[mPos] + dir + n) % n;
        WatchUi.requestUpdate();
    }

    function charAt(slot as Lang.Number) as Lang.String {
        return SQ_NAME_CHARS.substring(mChars[slot], mChars[slot] + 1);
    }

    // The name typed so far, up to the current slot, without trailing spaces.
    function typed() as Lang.String {
        var last = -1;
        for (var i = 0; i <= mPos; i++) {
            if (mChars[i] != 0) {
                last = i;
            }
        }
        var s = "";
        for (var j = 0; j <= last; j++) {
            s = s + charAt(j);
        }
        return s;
    }

    function pressSelect() as Void {
        if (mPos < SQ_NAME_SLOTS - 1) {
            mPos++;
            WatchUi.requestUpdate();
            return;
        }
        save();
    }

    function save() as Void {
        var name = typed();
        if (name.length() == 0) {
            name = "Runner";
        }
        sqSetFriendName(name);
        // Back to Friends. The sync reloads the menu so the new name shows.
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        new SQFriendsService(:sync, null).doSync(true);
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();

        sqCenter(dc, w, (h * 0.12).toNumber(), Graphics.FONT_SMALL, "Your name", Graphics.COLOR_WHITE);
        var t = typed();
        sqCenter(dc, w, (h * 0.3).toNumber(), Graphics.FONT_TINY, (t.length() == 0) ? "(blank)" : t, Graphics.COLOR_WHITE);

        // The letter being edited is shown in brackets. A space shows as _.
        var c = (mChars[mPos] == 0) ? "_" : charAt(mPos);
        sqCenter(dc, w, (h * 0.46).toNumber(), Graphics.FONT_MEDIUM, "[" + c + "]", Graphics.COLOR_GREEN);

        sqCenter(dc, w, (h * 0.66).toNumber(), Graphics.FONT_TINY, "Up/Down: letter", Graphics.COLOR_LT_GRAY);
        sqCenter(dc, w, (h * 0.77).toNumber(), Graphics.FONT_TINY, "Select: next", Graphics.COLOR_LT_GRAY);
        sqCenter(dc, w, (h * 0.87).toNumber(), Graphics.FONT_TINY, "Menu: save", Graphics.COLOR_LT_GRAY);
    }
}

class NameEditDelegate extends WatchUi.BehaviorDelegate {
    var mView;

    function initialize(view) {
        BehaviorDelegate.initialize();
        mView = view;
    }

    function onPreviousPage() {
        mView.change(1);
        return true;
    }

    function onNextPage() {
        mView.change(-1);
        return true;
    }

    function onSwipe(swipeEvent) {
        var dir = swipeEvent.getDirection();
        if (dir == WatchUi.SWIPE_UP) {
            mView.change(1);
            return true;
        }
        if (dir == WatchUi.SWIPE_DOWN) {
            mView.change(-1);
            return true;
        }
        return false;
    }

    function onSelect() {
        mView.pressSelect();
        return true;
    }

    function onTap(clickEvent) {
        mView.pressSelect();
        return true;
    }

    function onMenu() {
        mView.save();
        return true;
    }
}

// ---------- Friend detail ----------

// A friend's avatar, streak and best streak, as they last synced.
class FriendDetailView extends WatchUi.View {
    var mRow;

    // Row: [pub, name, streak, best, day, stage, look]
    function initialize(row as Lang.Array) {
        View.initialize();
        mRow = row;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();

        var stage = sqNum(mRow[5]);
        if (stage >= SQ_STAGE_NAMES.size()) { stage = SQ_STAGE_NAMES.size() - 1; }
        var look = sqNum(mRow[6]);
        if (look >= SQ_LOOK_NAMES.size()) { look = SQ_LOOK_NAMES.size() - 1; }

        sqCenter(dc, w, (h * 0.13).toNumber(), Graphics.FONT_SMALL, mRow[1] as Lang.String, Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.23).toNumber(), Graphics.FONT_TINY,
            SQ_STAGE_NAMES[stage] + " " + SQ_LOOK_NAMES[look], Graphics.COLOR_GREEN);
        sqDrawPerson(dc, w / 2, (h * 0.47).toNumber(), sqScale(h), stage, 0, look);
        sqCenter(dc, w, (h * 0.73).toNumber(), Graphics.FONT_TINY,
            sqNum(mRow[2]).toString() + " day streak", Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.84).toNumber(), Graphics.FONT_TINY,
            "Best " + sqNum(mRow[3]).toString() + " days", Graphics.COLOR_LT_GRAY);
    }

    // Select opens the friend actions: nudge or remove.
    function pressSelect() as Void {
        var a = new FriendActionMenu(mRow[0] as Lang.String, mRow[1] as Lang.String);
        WatchUi.pushView(a, new FriendActionDelegate(mRow[0] as Lang.String, mRow[1] as Lang.String), WatchUi.SLIDE_LEFT);
    }
}

// ---------- Friend actions ----------

// Opened by selecting a friend's avatar: send a nudge or remove the friend.
class FriendActionMenu extends WatchUi.Menu2 {
    function initialize(pub, name) {
        Menu2.initialize({:title => name});
        addItem(new WatchUi.MenuItem("Send nudge", "Preset messages", :nudge, {}));
        addItem(new WatchUi.MenuItem("Remove friend", null, :remove, {}));
        addItem(new WatchUi.MenuItem("Back", null, :back, {}));
    }
}

class FriendActionDelegate extends WatchUi.Menu2InputDelegate {
    var mPub;
    var mName;

    function initialize(pub, name) {
        Menu2InputDelegate.initialize();
        mPub = pub;
        mName = name;
    }

    function onSelect(item) {
        var id = item.getId();
        if (id == :nudge) {
            WatchUi.pushView(new NudgeMenu(), new NudgeDelegate(mPub, mName), WatchUi.SLIDE_LEFT);
        } else if (id == :remove) {
            // Yes will pop the confirm menu, the action menu and the avatar screen.
            WatchUi.pushView(new ConfirmMenu("Remove " + mName + "?"),
                new ConfirmDelegate("unfriend", mPub, mName, 3), WatchUi.SLIDE_LEFT);
        } else {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
    }
}

// Preset nudges. Friends only see the preset text.
class NudgeMenu extends WatchUi.Menu2 {
    function initialize() {
        Menu2.initialize({:title => "Send nudge"});
        for (var i = 0; i < SQ_NUDGE_TEXTS.size(); i++) {
            addItem(new WatchUi.MenuItem(SQ_NUDGE_TEXTS[i], null, i, {}));
        }
    }
}

class NudgeDelegate extends WatchUi.Menu2InputDelegate {
    var mPub;
    var mName;

    function initialize(pub, name) {
        Menu2InputDelegate.initialize();
        mPub = pub;
        mName = name;
    }

    function onSelect(item) {
        var idx = item.getId() as Lang.Number;
        // Close the nudge menu, the action menu and the avatar screen.
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        new SQFriendsService(:nudge, "Nudge sent to " + mName).doNudge(mPub, idx);
    }
}

// Yes or No. Yes runs the action, then pops the given number of screens.
// No only closes this menu.
class ConfirmMenu extends WatchUi.Menu2 {
    function initialize(title) {
        Menu2.initialize({:title => title});
        addItem(new WatchUi.MenuItem("Yes", null, :yes, {}));
        addItem(new WatchUi.MenuItem("No", null, :no, {}));
    }
}

class ConfirmDelegate extends WatchUi.Menu2InputDelegate {
    var mAction;
    var mPub;
    var mName;
    var mPops;

    function initialize(action, pub, name, pops) {
        Menu2InputDelegate.initialize();
        mAction = action;
        mPub = pub;
        mName = name;
        mPops = pops;
    }

    function onSelect(item) {
        if (item.getId() != :yes) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            return;
        }
        for (var i = 0; i < mPops; i++) {
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        }
        if (mAction.equals("cancel")) {
            new SQFriendsService(:cancel, "Request cancelled").doCancel(mPub);
        } else {
            new SQFriendsService(:unfriend, mName + " removed").doUnfriend(mPub);
        }
    }
}

// Weekly steps for you and your friends, highest first.
class LeaderboardMenu extends WatchUi.Menu2 {
    function initialize() {
        Menu2.initialize({:title => "Weekly steps"});
        var names = [sqFriendName() + " (you)"];
        var steps = [sqGetInt("myWeekSteps", 0)];
        var rows = sqCachedFriends();
        for (var i = 0; i < rows.size(); i++) {
            var r = rows[i] as Lang.Array;
            names.add(r[1] as Lang.String);
            steps.add((r.size() > 7) ? sqNum(r[7]) : 0);
        }
        // Insertion sort, largest first. The lists are short.
        for (var a = 1; a < steps.size(); a++) {
            var v = steps[a];
            var nm = names[a];
            var b = a - 1;
            while (b >= 0 && steps[b] < v) {
                steps[b + 1] = steps[b];
                names[b + 1] = names[b];
                b--;
            }
            steps[b + 1] = v;
            names[b + 1] = nm;
        }
        for (var k = 0; k < steps.size(); k++) {
            addItem(new WatchUi.MenuItem(names[k] as Lang.String, steps[k].toString() + " steps", k, {}));
        }
    }
}

class LeaderboardDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        // Read-only list.
    }
}

// ---------- Friend requests ----------

// Requests waiting for you. Select one to accept or decline.
class RequestsMenu extends WatchUi.Menu2 {
    function initialize() {
        Menu2.initialize({:title => "Requests"});
        var reqs = sqCachedRequests();
        if (reqs.size() == 0) {
            addItem(new WatchUi.MenuItem("No requests", null, :none, {}));
        }
        for (var i = 0; i < reqs.size(); i++) {
            var r = reqs[i] as Lang.Array;
            addItem(new WatchUi.MenuItem(r[1] as Lang.String, "Tap to answer", i, {}));
        }
    }
}

class RequestsMenuDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        var id = item.getId();
        if (id instanceof Lang.Number) {
            var reqs = sqCachedRequests();
            if (id < reqs.size()) {
                var r = reqs[id] as Lang.Array;
                var menu = new RequestActionMenu(r[1] as Lang.String);
                WatchUi.pushView(menu, new RequestActionDelegate(r[0], r[1]), WatchUi.SLIDE_LEFT);
            }
        }
    }
}

class RequestActionMenu extends WatchUi.Menu2 {
    function initialize(name) {
        Menu2.initialize({:title => name});
        addItem(new WatchUi.MenuItem("Accept", "Become friends", :accept, {}));
        addItem(new WatchUi.MenuItem("Decline", null, :decline, {}));
        addItem(new WatchUi.MenuItem("Not now", null, :cancel, {}));
    }
}

class RequestActionDelegate extends WatchUi.Menu2InputDelegate {
    var mPub;
    var mName;

    function initialize(pub, name) {
        Menu2InputDelegate.initialize();
        mPub = pub;
        mName = name;
    }

    function onSelect(item) {
        var id = item.getId();
        if (id == :accept) {
            // Close this menu and the Requests list, then reload Friends.
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
            new SQFriendsService(:accept, "Friends with " + mName).doAccept(mPub);
        } else if (id == :decline) {
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
            new SQFriendsService(:decline, null).doDecline(mPub);
        } else {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
    }
}

// ---------- Motivator ----------

class MotivatorView extends WatchUi.View {
    var mIndex = 0;

    function initialize() {
        View.initialize();
    }

    function onShow() {
        mIndex = sqGetInt("quoteIndex", 0) % SQ_QUOTES.size();
        WatchUi.requestUpdate();
    }

    // Select shows the next quote and remembers which one it was.
    function pressSelect() as Void {
        mIndex = (mIndex + 1) % SQ_QUOTES.size();
        Application.Storage.setValue("quoteIndex", mIndex);
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();

        sqCenter(dc, w, (h * 0.16).toNumber(), Graphics.FONT_SMALL, "Motivator", Graphics.COLOR_GREEN);
        sqCenter(dc, w, (h * 0.45).toNumber(), sqRowFont(w), SQ_QUOTES[mIndex][0], Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.58).toNumber(), sqRowFont(w), SQ_QUOTES[mIndex][1], Graphics.COLOR_WHITE);
        sqCenter(dc, w, (h * 0.8).toNumber(), Graphics.FONT_TINY, "Select: next quote", Graphics.COLOR_LT_GRAY);
    }
}
