import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.PersistedContent;
import Toybox.Time;
import Toybox.WatchUi;

// Base URL of the Cloudflare Worker (npx wrangler deploy).
const SQ_API_BASE = "https://step-quest-api.dannykriegel.workers.dev";

// Storage keys
const SQ_KEY_FRIEND_ID = "friendId";
const SQ_KEY_FRIEND_CODE = "friendCode";
const SQ_KEY_FRIEND_NAME = "friendName";
const SQ_KEY_FRIEND_CACHE = "friendCache";        // rows: [pub, name, streak, best, day, stage, look, week]
const SQ_KEY_FRIEND_CACHE_AT = "friendCacheAt";
const SQ_KEY_FRIEND_REQUESTS = "friendRequests";  // rows: [pub, name]
const SQ_KEY_FRIEND_SENT = "friendSent";          // rows: [pub, name]
const SQ_KEY_NUDGE = "nudgeLine";                // latest nudge, e.g. "Alex: Keep it up!"

// Preset nudges. The index is sent to the server, so friends can't send
// arbitrary text. Keep this list in step with NUDGE_TEXTS on the server.
const SQ_NUDGE_TEXTS = [
    "Keep it up!",
    "Get moving, you've got this!",
    "Nice streak!",
    "Eating my dust yet?",
    "Even my dog walks more.",
    "Catch up if you can.",
    "Quit napping, go walk."
];

// Letters the name editor cycles through. Slot 0 is a space, which ends a name.
const SQ_NAME_CHARS = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789abcdefghijklmnopqrstuvwxyz";
const SQ_NAME_SLOTS = 12;

// Returns the stored user id, or null if we haven't joined yet.
function sqFriendId() {
    var v = Application.Storage.getValue(SQ_KEY_FRIEND_ID);
    if (v instanceof Lang.String) {
        return v;
    }
    return null;
}

function sqFriendCode() {
    var v = Application.Storage.getValue(SQ_KEY_FRIEND_CODE);
    if (v instanceof Lang.String) {
        return v;
    }
    return "------";
}

function sqFriendName() {
    var v = Application.Storage.getValue(SQ_KEY_FRIEND_NAME);
    if (v instanceof Lang.String && v.length() > 0) {
        return v;
    }
    return "Runner";
}

function sqSetFriendName(name as Lang.String) as Void {
    Application.Storage.setValue(SQ_KEY_FRIEND_NAME, name);
}

// Reads a stored list of rows, or an empty list.
// Reads a stored list of rows. A row must have at least minSize entries, with
// text for the first two and numbers after that. Rows saved by older builds
// don't match, so they're dropped here instead of crashing the menus. The
// next Refresh fills the list again.
function sqCachedRows(key, minSize as Lang.Number) as Lang.Array {
    var out = [];
    var v = Application.Storage.getValue(key);
    if (!(v instanceof Lang.Array)) {
        return out;
    }
    for (var i = 0; i < v.size(); i++) {
        var r = v[i];
        if (!(r instanceof Lang.Array) || r.size() < minSize) {
            continue;
        }
        if (!(r[0] instanceof Lang.String) || !(r[1] instanceof Lang.String)) {
            continue;
        }
        var good = true;
        for (var j = 2; j < r.size(); j++) {
            if (!(r[j] instanceof Lang.Number)) {
                good = false;
            }
        }
        if (good) {
            out.add(r);
        }
    }
    return out;
}

// Friend rows: [pub, name, streak, best, day, stage, look, week]
function sqCachedFriends() as Lang.Array {
    return sqCachedRows(SQ_KEY_FRIEND_CACHE, 7);
}

// Request and sent rows: [pub, name]
function sqCachedRequests() as Lang.Array {
    return sqCachedRows(SQ_KEY_FRIEND_REQUESTS, 2);
}

function sqCachedSent() as Lang.Array {
    return sqCachedRows(SQ_KEY_FRIEND_SENT, 2);
}

// Safe readers for values that came back from the server.
function sqNum(v) as Lang.Number {
    if (v instanceof Lang.Number) {
        return v;
    }
    return 0;
}

function sqStr(v, fallback as Lang.String) as Lang.String {
    if (v instanceof Lang.String) {
        return v;
    }
    return fallback;
}

// Turns a server list of { pub, name } into rows of [pub, name].
function sqPackPeople(list) as Lang.Array {
    var out = [];
    if (list instanceof Lang.Array) {
        for (var i = 0; i < list.size(); i++) {
            var p = list[i];
            if (p instanceof Lang.Dictionary) {
                out.add([sqStr(p["pub"], ""), sqStr(p["name"], "Runner")]);
            }
        }
    }
    return out;
}

// Request options live in a plain function. responseType is left unset on
// purpose: setting it breaks when the server's Content-Type doesn't match.
function sqRequestOptions(isPost as Lang.Boolean) {
    if (isPost) {
        return {
            :method => Communications.HTTP_REQUEST_METHOD_POST,
            :headers => { "Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON }
        };
    }
    return {
        :method => Communications.HTTP_REQUEST_METHOD_GET
    };
}

// Goes back to the Friends menu with fresh contents.
function sqShowFriends() {
    WatchUi.switchToView(new FriendsMenu(), new FriendsMenuDelegate(), WatchUi.SLIDE_IMMEDIATE);
}

// Text for a failed request: the server's message if it sent one, plus the code.
function sqErrorText(code as Lang.Number, data) as Lang.String {
    if (data instanceof Lang.Dictionary) {
        var e = data["error"];
        if (e instanceof Lang.String) {
            return e + " (" + code.toString() + ")";
        }
    }
    return "code " + code.toString();
}

// One object per request. Its own onResponse method receives the reply and
// does the work for its kind. flash is an optional message to show after the
// Friends menu reloads.
class SQFriendsService {
    var mKind;
    var mFlash;
    var mThenFetch = false;
    // Silent requests (the sync when the app opens) change no screens and
    // show no errors. Any nudge is kept for the main screen.
    var mSilent = false;

    function initialize(kind, flash) {
        mKind = kind;
        mFlash = flash;
    }

    // Runs when the app opens: sync, then fetch, without changing screens.
    function doOpenSync() {
        if (sqFriendId() == null) {
            return;
        }
        mSilent = true;
        doSync(true);
    }

    function doJoin() {
        send("/join", { "name" => sqFriendName() }, true);
    }

    function doFetch() {
        var id = sqFriendId();
        if (id == null) {
            sqMessageView("Join friends first");
            return;
        }
        send("/friends?id=" + id, null, false);
    }

    // Sends a friend request to the person who owns this code.
    function doRequest(code) {
        var id = sqFriendId();
        if (id == null) {
            sqMessageView("Join friends first");
            return;
        }
        send("/request", { "id" => id, "code" => code }, true);
    }

    // Each of these takes a friend's public handle (pub).
    function doAccept(pub) {
        sendWithPub("/accept", pub);
    }

    function doDecline(pub) {
        sendWithPub("/decline", pub);
    }

    function doCancel(pub) {
        sendWithPub("/cancel", pub);
    }

    function doUnfriend(pub) {
        sendWithPub("/unfriend", pub);
    }

    // Sends one of the preset nudges (an index into SQ_NUDGE_TEXTS).
    function doNudge(pub, nudge) {
        var id = sqFriendId();
        if (id == null) {
            sqMessageView("Join friends first");
            return;
        }
        send("/nudge", { "id" => id, "pub" => pub, "nudge" => nudge }, true);
    }

    function sendWithPub(path as Lang.String, pub) {
        var id = sqFriendId();
        if (id == null) {
            sqMessageView("Join friends first");
            return;
        }
        send(path, { "id" => id, "pub" => pub }, true);
    }

    // Sends our name, streak, level, look and this week's steps. Friends can
    // see these, and the leaderboard ranks by week. With thenFetch set, the
    // Friends menu reloads after the sync.
    function doSync(thenFetch) {
        mThenFetch = thenFetch;
        var id = sqFriendId();
        if (id == null) {
            sqMessageView("Join friends first");
            return;
        }
        var stage = sqStage(sqLevel(sqGetInt("xp", 0)));
        send("/sync", {
            "id" => id,
            "name" => sqFriendName(),
            "streak" => sqCurrentStreak(),
            "best" => sqGetInt("bestStreak", 0),
            "day" => sqTodayNumber(),
            "stage" => stage,
            "look" => sqGetInt("look", 0),
            "week" => sqGetInt("myWeekSteps", 0)
        }, true);
    }

    function send(path as Lang.String, body, isPost as Lang.Boolean) {
        Communications.makeWebRequest(SQ_API_BASE + path, body, sqRequestOptions(isPost), method(:onResponse));
    }

    function onResponse(code as Lang.Number, data as Null or Lang.ByteArray or Lang.Dictionary or Lang.String or PersistedContent.Iterator) as Void {
        var ok = (code == 200) && (data instanceof Lang.Dictionary);

        if (mKind == :join) {
            if (ok) {
                var d = data as Lang.Dictionary;
                var id = d["id"];
                var c = d["code"];
                if (id instanceof Lang.String && c instanceof Lang.String) {
                    Application.Storage.setValue(SQ_KEY_FRIEND_ID, id);
                    Application.Storage.setValue(SQ_KEY_FRIEND_CODE, c);
                }
                sqShowFriends();
            } else {
                sqMessageView("Join failed: " + sqErrorText(code, data));
            }
        } else if (mKind == :fetch) {
            if (ok) {
                var d = data as Lang.Dictionary;
                var list = d["friends"];
                var cache = [];
                if (list instanceof Lang.Array) {
                    for (var i = 0; i < list.size(); i++) {
                        var f = list[i];
                        if (f instanceof Lang.Dictionary) {
                            cache.add([
                                sqStr(f["pub"], ""),
                                sqStr(f["name"], "Runner"),
                                sqNum(f["streak"]),
                                sqNum(f["best"]),
                                sqNum(f["day"]),
                                sqNum(f["stage"]),
                                sqNum(f["look"]),
                                sqNum(f["week"])
                            ]);
                        }
                    }
                }
                Application.Storage.setValue(SQ_KEY_FRIEND_CACHE, cache);
                Application.Storage.setValue(SQ_KEY_FRIEND_CACHE_AT, Time.now().value());
                Application.Storage.setValue(SQ_KEY_FRIEND_REQUESTS, sqPackPeople(d["requests"]));
                Application.Storage.setValue(SQ_KEY_FRIEND_SENT, sqPackPeople(d["sent"]));

                // Nudges arrive once. Keep the first one for the main screen,
                // and show it as a message unless a flash is already set.
                var flash = mFlash;
                var nudges = d["nudges"];
                if (nudges instanceof Lang.Array && nudges.size() > 0) {
                    var n = nudges[0];
                    if (n instanceof Lang.Dictionary) {
                        Application.Storage.setValue(SQ_KEY_NUDGE,
                            sqStr(n["from"], "A friend") + ": " + sqStr(n["text"], ""));
                        if (flash == null) {
                            flash = sqStr(n["from"], "A friend") + " nudged you: " + sqStr(n["text"], "");
                        }
                    }
                }

                if (mSilent) {
                    WatchUi.requestUpdate();
                    return;
                }
                sqShowFriends();
                if (flash != null) {
                    sqMessageView(flash);
                }
            } else if (!mSilent) {
                sqMessageView("Could not update friends: " + sqErrorText(code, data));
            }
        } else if (mKind == :request) {
            if (ok) {
                var d = data as Lang.Dictionary;
                var st = sqStr(d["status"], "sent");
                var nm = sqStr(d["name"], "them");
                var flash = st.equals("friends") ? ("Friends with " + nm) : ("Request sent to " + nm);
                new SQFriendsService(:fetch, flash).doFetch();
            } else {
                sqMessageView("Request failed: " + sqErrorText(code, data));
            }
        } else if (mKind == :accept) {
            if (ok) {
                new SQFriendsService(:fetch, mFlash).doFetch();
            } else {
                sqMessageView("Accept failed: " + sqErrorText(code, data));
            }
        } else if (mKind == :decline || mKind == :cancel || mKind == :unfriend) {
            if (ok) {
                new SQFriendsService(:fetch, mFlash).doFetch();
            } else {
                sqMessageView("Could not update friends: " + sqErrorText(code, data));
            }
        } else if (mKind == :nudge) {
            if (ok) {
                sqMessageView(mFlash);
            } else {
                sqMessageView("Nudge failed: " + sqErrorText(code, data));
            }
        } else if (mKind == :sync) {
            // A failed sync is tried again next time. The list still reloads.
            if (mThenFetch) {
                var f = new SQFriendsService(:fetch, null);
                f.mSilent = mSilent;
                f.doFetch();
            }
        }
    }
}
