import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.PersistedContent;
import Toybox.System;
import Toybox.WatchUi;

// Storage keys saved in a backup. Anything not listed stays on this watch.
const SQ_BACKUP_KEYS = ["setupDone", "startDay", "durationIndex", "xp", "streak", "bestStreak",
    "lastComplete", "coins", "look", "ownedLooks", "shields", "shieldWeek", "theme", "targets",
    "checks", "checksDay", "metBits", "locked", "weekKey", "weekBits", "questDays", "questBest",
    "questsDone", "stepDay", "stepLast", "stepBank", "friendName"];

// This watch's ID. Garmin says it stays the same across reinstalls. Returns
// null on watches that don't report it, which means backup can't be used.
function sqDeviceKey() {
    var s = System.getDeviceSettings();
    if (s has :uniqueIdentifier) {
        return s.uniqueIdentifier;
    }
    return null;
}

// Auto backup is on when the user turns it on in the Backup menu.
function sqBackupOn() as Lang.Boolean {
    return sqGetInt("backupOn", 0) == 1;
}

// Collects the backup keys that have values.
function sqBackupData() as Lang.Dictionary {
    var d = {};
    for (var i = 0; i < SQ_BACKUP_KEYS.size(); i++) {
        var k = SQ_BACKUP_KEYS[i];
        var v = Application.Storage.getValue(k);
        if (v != null) {
            d[k] = v;
        }
    }
    return d;
}

// Writes restored values back, but only for keys on the backup list.
function sqApplyBackup(data as Lang.Dictionary) as Void {
    for (var i = 0; i < SQ_BACKUP_KEYS.size(); i++) {
        var k = SQ_BACKUP_KEYS[i];
        var v = data[k];
        if (v != null) {
            Application.Storage.setValue(k, v);
        }
    }
}

// Backup requests. Each instance does one kind of request.
class SQBackupService {
    var mKind;
    var mShow = false;

    function initialize() {
        mKind = :none;
    }

    // Saves progress. Automatic saves (show false) only run when auto backup
    // is on. A manual save (show true) also reports the result.
    function doSave(show as Lang.Boolean) {
        mShow = show;
        if (!show && !sqBackupOn()) {
            return;
        }
        if (sqDeviceKey() == null) {
            if (show) { sqMessageView("Backup isn't supported on this watch"); }
            return;
        }
        // Create the account first if this watch has none yet.
        if (sqFriendId() == null) {
            mKind = :joinforsave;
            Communications.makeWebRequest(SQ_API_BASE + "/join", { "name" => sqFriendName() },
                sqRequestOptions(true), method(:onResponse));
            return;
        }
        mKind = :save;
        Application.Storage.setValue("backupDay", sqTodayNumber());
        send("/backup/save", { "device" => sqDeviceKey(), "id" => sqFriendId(), "data" => sqBackupData() }, true);
    }

    // Looks for a backup for this watch, and restores it if there is one.
    function doRestore() {
        mKind = :restore;
        if (sqDeviceKey() == null) {
            sqMessageView("Backup isn't supported on this watch");
            return;
        }
        send("/backup/restore", { "device" => sqDeviceKey() }, true);
    }

    function send(path as Lang.String, body, isPost as Lang.Boolean) {
        Communications.makeWebRequest(SQ_API_BASE + path, body, sqRequestOptions(isPost), method(:onResponse));
    }

    function onResponse(code as Lang.Number, data as Null or Lang.ByteArray or Lang.Dictionary or Lang.String or PersistedContent.Iterator) as Void {
        var ok = (code == 200) && (data instanceof Lang.Dictionary);

        if (mKind == :joinforsave) {
            if (!ok) {
                if (mShow) { sqMessageView("Backup failed: " + sqErrorText(code, data)); }
                return;
            }
            var j = data as Lang.Dictionary;
            var jid = j["id"];
            var jcode = j["code"];
            if (jid instanceof Lang.String && jcode instanceof Lang.String) {
                Application.Storage.setValue(SQ_KEY_FRIEND_ID, jid);
                Application.Storage.setValue(SQ_KEY_FRIEND_CODE, jcode);
            }
            new SQBackupService().doSave(mShow);
        } else if (mKind == :save) {
            if (mShow) {
                if (ok) {
                    sqMessageView("Backed up");
                } else {
                    sqMessageView("Backup failed: " + sqErrorText(code, data));
                }
            }
            // Automatic saves are silent. A failed one is tried again tomorrow.
        } else if (mKind == :restore) {
            if (!ok) {
                if (code == 404) {
                    sqMessageView("No backup found for this watch");
                } else {
                    sqMessageView("Restore failed: " + sqErrorText(code, data));
                }
                return;
            }
            var r = data as Lang.Dictionary;
            var rid = r["id"];
            var rcode = r["friendCode"];
            if (rid instanceof Lang.String) {
                Application.Storage.setValue(SQ_KEY_FRIEND_ID, rid);
            }
            if (rcode instanceof Lang.String) {
                Application.Storage.setValue(SQ_KEY_FRIEND_CODE, rcode);
            }
            var bd = r["data"];
            if (bd instanceof Lang.Dictionary) {
                sqApplyBackup(bd);
            }
            // The restored progress counts as set up, and auto backup stays on.
            Application.Storage.setValue("setupDone", 1);
            Application.Storage.setValue("backupOn", 1);
            // Replace the goals screen with the quest screen.
            var q = new StepQuestView();
            WatchUi.switchToView(q, new StepQuestDelegate(q), WatchUi.SLIDE_IMMEDIATE);
            sqMessageView("Progress restored");
        }
    }
}

// Support address shown in the Backup menu. The watch can't open an email
// app, so the address is shown to copy.
const SQ_SUPPORT_EMAIL = "daniel.kriegel@icloud.com";

// Deletes this account's server data: friends, requests and cloud backup.
// Progress on this watch is kept.
class SQDeleteService {
    function doDelete() {
        var id = sqFriendId();
        if (id == null) {
            sqClearCloudState();
            sqMessageView("Cloud data deleted");
            return;
        }
        Communications.makeWebRequest(SQ_API_BASE + "/delete", { "id" => id },
            sqRequestOptions(true), method(:onResponse));
    }

    function onResponse(code as Lang.Number, data as Null or Lang.ByteArray or Lang.Dictionary or Lang.String or PersistedContent.Iterator) as Void {
        // 404 means the account is already gone, so the local copy is cleared too.
        if (code == 200 || code == 404) {
            sqClearCloudState();
            sqMessageView("Cloud data deleted");
        } else {
            sqMessageView("Delete failed: " + sqErrorText(code, data));
        }
    }
}

// Forgets the account on this watch. Called only after the server confirms
// (or says the account is already gone), so a failed delete can be retried.
function sqClearCloudState() {
    Application.Storage.deleteValue(SQ_KEY_FRIEND_ID);
    Application.Storage.deleteValue(SQ_KEY_FRIEND_CODE);
    Application.Storage.deleteValue(SQ_KEY_FRIEND_CACHE);
    Application.Storage.deleteValue(SQ_KEY_FRIEND_CACHE_AT);
    Application.Storage.deleteValue(SQ_KEY_FRIEND_REQUESTS);
    Application.Storage.deleteValue(SQ_KEY_FRIEND_SENT);
    Application.Storage.deleteValue(SQ_KEY_NUDGE);
    Application.Storage.deleteValue("backupDay");
    Application.Storage.setValue("backupOn", 0);
}

// Confirmation before deleting cloud data.
class SQDeleteMenu extends WatchUi.Menu2 {
    function initialize() {
        Menu2.initialize({:title => "Delete cloud?"});
        addItem(new WatchUi.MenuItem("Yes, delete", "Friends and backup", :yes, {}));
        addItem(new WatchUi.MenuItem("No, keep it", null, :no, {}));
    }
}

class SQDeleteMenuDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (item.getId() == :yes) {
            new SQDeleteService().doDelete();
        }
    }
}

// Backup settings, opened from the main menu.
class BackupMenu extends WatchUi.Menu2 {
    function initialize() {
        Menu2.initialize({:title => "Backup"});
        addItem(new WatchUi.MenuItem("Back up now", "Save progress to the cloud", :now, {}));
        if (sqBackupOn()) {
            addItem(new WatchUi.MenuItem("Auto backup: on", "Saved once a day", :toggle, {}));
        } else {
            addItem(new WatchUi.MenuItem("Auto backup: off", "Turn on to save daily", :toggle, {}));
        }
        addItem(new WatchUi.MenuItem("Delete cloud data", "Friends and backup", :delete, {}));
        addItem(new WatchUi.MenuItem("Contact support", SQ_SUPPORT_EMAIL, :contact, {}));
    }
}

class BackupMenuDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        var id = item.getId();
        if (id == :now) {
            new SQBackupService().doSave(true);
        } else if (id == :toggle) {
            var on = !sqBackupOn();
            Application.Storage.setValue("backupOn", on ? 1 : 0);
            if (on) {
                new SQBackupService().doSave(true);
            }
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        } else if (id == :delete) {
            WatchUi.pushView(new SQDeleteMenu(), new SQDeleteMenuDelegate(), WatchUi.SLIDE_UP);
        } else if (id == :contact) {
            sqMessageView("Email: " + SQ_SUPPORT_EMAIL);
        }
    }
}
