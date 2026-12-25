import Toybox.Application;
import Toybox.Attention;
import Toybox.ActivityMonitor;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

const SQ_XP_PER_GOAL = 25;
const SQ_XP_DAY_BONUS = 50;
const SQ_XP_PER_LEVEL = 200;
const SQ_CM_PER_MILE = 160934.4;
const SQ_STEPS_PER_COIN = 1000;
// Level needed to reach each avatar stage (index = stage).
const SQ_STAGE_LEVELS = [1, 2, 4, 7];
const SQ_STAGE_NAMES = ["Beginner", "Rookie", "Athlete", "Champion"];
// Looks for sale: name and price in coins. Look 0 is free and owned.
const SQ_LOOK_NAMES = ["Classic", "Runner", "Trainer", "Pro", "Gold", "Legend"];
const SQ_LOOK_COSTS = [0, 50, 100, 250, 500, 1000];
// Each quote is two lines so it fits the watch screen. Keep each line under
// about 20 characters so it stays inside the round screen.
const SQ_QUOTES = [
    ["Small steps add up", "to big changes."],
    ["Speed is optional.", "Just don't stop."],
    ["Future you sees", "what you do today."],
    ["The only bad workout", "is the one skipped."],
    ["Discipline outlasts", "motivation."],
    ["Sore today,", "stronger tomorrow."],
    ["One more lap.", "That's the secret."],
    ["Consistency wins", "quietly."]
];

// Storage helper with a default for missing keys.
function sqGetInt(key as Lang.String, def as Lang.Number) as Lang.Number {
    var v = Application.Storage.getValue(key);
    return (v != null) ? (v as Lang.Number) : def;
}

// Today as a day number (seconds since epoch / 86400).
// Day number in the watch's local time, so the day changes at local midnight.
// (Previously this was UTC, which moved the day at 6 p.m. in Chicago.)
function sqTodayNumber() as Lang.Number {
    var offset = System.getClockTime().timeZoneOffset;
    return (Time.now().value() + offset) / 86400;
}

function sqLevel(xp as Lang.Number) as Lang.Number {
    return xp / SQ_XP_PER_LEVEL + 1;
}

// Avatar stage index, based on level.
function sqStage(level as Lang.Number) as Lang.Number {
    var s = 0;
    for (var i = 0; i < SQ_STAGE_LEVELS.size(); i++) {
        if (level >= SQ_STAGE_LEVELS[i]) {
            s = i;
        }
    }
    return s;
}

// XP still needed to reach the next avatar stage, or -1 at the top stage.
function sqXpToNextStage(xp as Lang.Number) as Lang.Number {
    var level = sqLevel(xp);
    for (var i = 0; i < SQ_STAGE_LEVELS.size(); i++) {
        if (SQ_STAGE_LEVELS[i] > level) {
            return (SQ_STAGE_LEVELS[i] - 1) * SQ_XP_PER_LEVEL - xp;
        }
    }
    return -1;
}

// Streak still counts if today or yesterday was a complete day.
function sqCurrentStreak() as Lang.Number {
    var today = sqTodayNumber();
    var lastComplete = sqGetInt("lastComplete", -1);
    if (lastComplete == today || lastComplete == today - 1) {
        return sqGetInt("streak", 0);
    }
    return 0;
}

function sqLocked() as Lang.Boolean {
    return sqGetInt("locked", 0) == 1;
}

// 0 = New Year theme, 1 = any time of year.
function sqTheme() as Lang.Number {
    return sqGetInt("theme", 0);
}

// Days from today until next January 1 (calendar days, leap years ignored).
function sqDaysToNewYear() as Lang.Number {
    var info = Time.Gregorian.info(Time.now(), Time.FORMAT_SHORT);
    var lengths = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    var days = 0;
    for (var m = info.month; m <= 12; m++) {
        days += lengths[m - 1];
    }
    return days - info.day + 1;
}

// Turns new steps into coins. Steps since the last read are added to a
// bank; every 1,000 banked steps become one coin.
function sqCreditSteps(steps as Lang.Number) as Void {
    var today = sqTodayNumber();
    var lastDay = sqGetInt("stepDay", -1);
    var lastSteps = sqGetInt("stepLast", 0);

    var delta = 0;
    if (lastDay == -1) {
        delta = 0;
    } else if (lastDay != today) {
        delta = steps;
    } else {
        delta = steps - lastSteps;
    }
    if (delta < 0) { delta = 0; }

    var bank = sqGetInt("stepBank", 0) + delta;
    var newCoins = bank / SQ_STEPS_PER_COIN;
    bank = bank % SQ_STEPS_PER_COIN;

    Application.Storage.setValue("stepBank", bank);
    Application.Storage.setValue("coins", sqGetInt("coins", 0) + newCoins);
    Application.Storage.setValue("stepDay", today);
    Application.Storage.setValue("stepLast", steps);
}

function sqCoins() as Lang.Number {
    return sqGetInt("coins", 0);
}

function sqOwnsLook(id as Lang.Number) as Lang.Boolean {
    if (id == 0) { return true; }
    var owned = Application.Storage.getValue("ownedLooks");
    if (owned == null) { return false; }
    var list = owned as Lang.Array;
    for (var i = 0; i < list.size(); i++) {
        if (list[i] == id) { return true; }
    }
    return false;
}

// Charges coins and records the look as owned. Returns false if short.
function sqBuyLook(id as Lang.Number) as Lang.Boolean {
    var cost = SQ_LOOK_COSTS[id];
    if (sqCoins() < cost) { return false; }

    var owned = Application.Storage.getValue("ownedLooks");
    var old = (owned != null) ? (owned as Lang.Array) : [0];
    var list = new [old.size() + 1];
    for (var i = 0; i < old.size(); i++) {
        list[i] = old[i];
    }
    list[old.size()] = id;
    Application.Storage.setValue("ownedLooks", list);
    Application.Storage.setValue("coins", sqCoins() - cost);
    return true;
}

function sqEquipLook(id as Lang.Number) as Void {
    Application.Storage.setValue("look", id);
}

// Streak shields: bought in the Shop, used automatically. One shield covers
// one missed day, and only one can be used per week.
const SQ_SHIELD_COST = 250;
const SQ_SHIELD_MAX = 3;
const SQ_SHIELD_MAX_PER_WEEK = 1;

// Monday of this week, as a day number.
function sqMondayNumber() as Lang.Number {
    var n = sqTodayNumber();
    // Day 0 (1 January 1970) was a Thursday, so Monday is 3 days after it.
    return n - (n + 3) % 7;
}

// Clears the day's check-ins and met goals when a new day starts. If a
// full day was missed, a shield can cover it. Without one, the streak
// resets and the lock-in ends.
function sqRollover() as Void {
    sqMigrateDayNumbers();
    var today = sqTodayNumber();
    var monday = sqMondayNumber();
    var lastComplete = sqGetInt("lastComplete", -1);
    if (sqGetInt("streak", 0) > 0 && lastComplete < today - 1) {
        var shieldsWeek = sqGetInt("shieldWeek", -1);
        var usedThisWeek = (shieldsWeek == monday) ? 1 : 0;
        if (lastComplete == today - 2 && sqGetInt("shields", 0) > 0 && usedThisWeek < SQ_SHIELD_MAX_PER_WEEK) {
            // The shield stands in for yesterday, so the streak carries on.
            Application.Storage.setValue("shields", sqGetInt("shields", 0) - 1);
            Application.Storage.setValue("shieldWeek", monday);
            Application.Storage.setValue("lastComplete", today - 1);
        } else {
            Application.Storage.setValue("streak", 0);
            Application.Storage.setValue("locked", 0);
        }
    }
    if (sqGetInt("checksDay", -1) != today) {
        Application.Storage.setValue("checks", [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
        Application.Storage.setValue("checksDay", today);
        Application.Storage.setValue("metBits", 0);
    }
    if (sqGetInt("weekKey", -1) != monday) {
        Application.Storage.setValue("weekKey", monday);
        Application.Storage.setValue("weekBits", 0);
    }
}

function sqShields() as Lang.Number {
    return sqGetInt("shields", 0);
}

// Charges coins for one shield. Returns false if the shop can't sell it.
function sqBuyShield() as Lang.Boolean {
    if (sqShields() >= SQ_SHIELD_MAX || sqCoins() < SQ_SHIELD_COST) {
        return false;
    }
    Application.Storage.setValue("coins", sqCoins() - SQ_SHIELD_COST);
    Application.Storage.setValue("shields", sqShields() + 1);
    return true;
}

// Weekly totals from Monday to today. Past days come from the watch's
// activity history. Today uses the live numbers, which the history doesn't
// include yet. Returns [steps, active minutes, distance in cm].
function sqWeekTotals(steps as Lang.Number, minutes as Lang.Number, cm as Lang.Number) as Lang.Array {
    var monday = sqMondayNumber();
    var today = sqTodayNumber();
    var s = steps;
    var m = minutes;
    var d = cm;
    var hist = ActivityMonitor.getHistory();
    for (var i = 0; i < hist.size(); i++) {
        var h = hist[i];
        if (h.startOfDay == null) { continue; }
        var day = h.startOfDay.value() / 86400;
        if (day < monday || day >= today) { continue; }
        if (h.steps != null) { s += h.steps; }
        if (h.activeMinutes != null) { m += h.activeMinutes.total; }
        if (h.distance != null) { d += h.distance; }
    }
    return [s, m, d];
}

// Checks the weekly goals (ids 8 to 10). Each one awards XP once per week.
// Returns [new hits, XP gained].
function sqEvaluateWeekly(steps as Lang.Number, minutes as Lang.Number, cm as Lang.Number,
        targets as Lang.Array, mult as Lang.Number) as Lang.Array {
    var totals = sqWeekTotals(steps, minutes, cm);
    Application.Storage.setValue("myWeekSteps", totals[0]);

    var bits = sqGetInt("weekBits", 0);
    var hits = 0;
    var xp = 0;
    for (var k = 0; k < 3; k++) {
        var tgt = targets[SQ_DAILY_COUNT + k] as Lang.Number;
        if (tgt < 0) { continue; }
        var done = false;
        if (k == 0) {
            done = totals[0] >= tgt;
        } else if (k == 1) {
            done = totals[1] >= tgt;
        } else {
            done = totals[2] >= tgt * SQ_CM_PER_MILE;
        }
        if (done && (bits & (1 << k)) == 0) {
            bits = bits | (1 << k);
            hits++;
            xp += SQ_XP_PER_GOAL * mult;
        }
    }
    Application.Storage.setValue("weekBits", bits);
    return [hits, xp];
}

// Returns [enabled daily goals, daily goals met today].
function sqCounts() as Lang.Array {
    var targets = sqTargets();
    var bits = sqGetInt("metBits", 0);
    var en = 0;
    var metCount = 0;
    for (var i = 0; i < SQ_DAILY_COUNT; i++) {
        if ((targets[i] as Lang.Number) >= 0) {
            en++;
            if ((bits & (1 << i)) != 0) { metCount++; }
        }
    }
    return [en, metCount];
}

// Checks every enabled goal against today's data. Awards XP the first time
// each goal is met (doubled while locked in), and counts a complete day
// once when all enabled goals are met. Returns true if something new
// happened, so the caller can vibrate.
function sqEvaluate() as Lang.Boolean {
    sqRollover();

    var info = ActivityMonitor.getInfo();
    var steps = (info.steps != null) ? info.steps : 0;
    var minutes = 0;
    if (info has :activeMinutesDay && info.activeMinutesDay != null) {
        minutes = (info.activeMinutesDay as ActivityMonitor.ActiveMinutes).total;
    }
    var cm = 0;
    if (info has :distance && info.distance != null) {
        cm = info.distance;
    }

    var targets = sqTargets();
    var checks = sqChecks();
    var bits = sqGetInt("metBits", 0);
    var mult = sqLocked() ? 2 : 1;
    var xpGain = 0;
    var newHits = 0;
    var enabled = 0;
    var met = 0;

    for (var i = 0; i < SQ_DAILY_COUNT; i++) {
        var tgt = targets[i] as Lang.Number;
        if (tgt < 0) { continue; }
        enabled++;

        var done = false;
        if (i == 0) {
            done = steps >= tgt;
        } else if (i == 1) {
            done = minutes >= tgt;
        } else if (i == 3) {
            done = cm >= tgt * SQ_CM_PER_MILE;
        } else {
            done = (checks[i] as Lang.Number) >= tgt;
        }

        if (done) {
            met++;
            if ((bits & (1 << i)) == 0) {
                bits = bits | (1 << i);
                newHits++;
                xpGain += SQ_XP_PER_GOAL * mult;
            }
        }
    }
    Application.Storage.setValue("metBits", bits);

    var weekly = sqEvaluateWeekly(steps, minutes, cm, targets, mult);
    newHits += weekly[0];
    xpGain += weekly[1];

    var celebrate = (newHits > 0);
    var today = sqTodayNumber();
    var lastComplete = sqGetInt("lastComplete", -1);
    if (enabled > 0 && met == enabled && lastComplete != today) {
        var streak = (lastComplete == today - 1) ? sqGetInt("streak", 0) + 1 : 1;
        Application.Storage.setValue("streak", streak);
        Application.Storage.setValue("lastComplete", today);
        Application.Storage.setValue("questDays", sqGetInt("questDays", 0) + 1);
        if (streak > sqGetInt("questBest", 0)) {
            Application.Storage.setValue("questBest", streak);
        }
        if (streak > sqGetInt("bestStreak", 0)) {
            Application.Storage.setValue("bestStreak", streak);
        }
        xpGain += SQ_XP_DAY_BONUS * mult;
        celebrate = true;
    }

    if (xpGain > 0) {
        Application.Storage.setValue("xp", sqGetInt("xp", 0) + xpGain);
    }
    return celebrate;
}

// Lock-in ends with the streak. Quest progress and coins are kept on restart.
function sqResetProgress() as Void {
    Application.Storage.setValue("questDays", 0);
    Application.Storage.setValue("questBest", 0);
    Application.Storage.setValue("xp", 0);
    Application.Storage.setValue("streak", 0);
    Application.Storage.setValue("lastComplete", -1);
    Application.Storage.setValue("locked", 0);
}

// True once the quest's last day has passed.
function sqQuestOver() as Lang.Boolean {
    var start = sqGetInt("startDay", -1);
    if (start < 0) {
        return false;
    }
    var dur = DURATIONS[sqGetInt("durationIndex", 0)];
    return sqTodayNumber() - start + 1 > dur;
}

// Day numbers used to be UTC. Once, move any saved day numbers that are
// ahead of today's local day back to today, so streaks aren't broken.
function sqMigrateDayNumbers() as Void {
    if (sqGetInt("dayVersion", 0) >= 2) {
        return;
    }
    var today = sqTodayNumber();
    if (sqGetInt("lastComplete", -1) > today) {
        Application.Storage.setValue("lastComplete", today);
    }
    if (sqGetInt("stepDay", -1) > today) {
        Application.Storage.setValue("stepDay", today);
    }
    if (sqGetInt("startDay", -1) > today) {
        Application.Storage.setValue("startDay", today);
    }
    Application.Storage.setValue("dayVersion", 2);
}

function sqClearAll() as Void {
    Application.Storage.deleteValue("startDay");
    Application.Storage.deleteValue("durationIndex");
    sqResetProgress();
}

function sqVibrate() as Void {
    if (Attention has :vibrate) {
        Attention.vibrate([new Attention.VibeProfile(60, 700)]);
    }
}

// Short status line for the main screen. Rotates once a minute.
function sqMessage(enabled as Lang.Number, met as Lang.Number, streak as Lang.Number) as Lang.String {
    var pick = Time.now().value() / 60;
    var options = ["You've got this"];

    if (enabled == 0) {
        options = ["Turn on a goal"];
    } else if (met == enabled) {
        options = ["Nice work today!", "Streak " + streak.toString() + " days"];
    } else if (met == 0) {
        options = ["Let's go!", "Start moving"];
    } else {
        options = ["Keep going!", "Almost there!"];
    }

    return options[pick % options.size()];
}

// Reads steps, credits coins, and checks every goal. Used when a screen
// opens without the quest screen running.
function sqBackgroundRefresh() as Void {
    var info = ActivityMonitor.getInfo();
    var steps = (info.steps != null) ? info.steps : 0;
    sqCreditSteps(steps);
    if (sqEvaluate()) {
        sqVibrate();
    }
}
