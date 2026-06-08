// Word Game — Controller
// Place in root prim (link 1) of the game linkset.
// Linked prims must have these descriptions set:
//   "letter"  — each letter tile (any count, scanned at startup)
//   "submit"  — submit button
//   "clear"   — clear/backspace button
//   "display" — MOAP scoreboard prim (display.lsl)

// ─── Link Message Codes ──────────────────────────────────────────────
integer MSG_LETTER = 100; // letter tile → root: "agent_key|name|letter"
integer MSG_SUBMIT = 101; // button → root: "agent_key|name"
integer MSG_CLEAR  = 102; // button → root: "agent_key"
integer MSG_HTML   = 200; // root → display: HTML string to serve

// ─── Game Configuration ──────────────────────────────────────────────
integer MAX_PLAYERS = 8;
integer GAME_SECS   = 180;
integer MIN_WORD    = 3;

// ─── Round Data ──────────────────────────────────────────────────────
// Letters: space-separated uppercase chars, 4–8 of them per round.
//          Each letter can be reused freely. All target words must be
//          spell-able using only the letters in the pool.
// Targets: pipe-separated uppercase words (formable from the pool).
list ROUND_LETTERS = [
    "S T O N E R",
    "F L A M E S",
    "C R U S H E"
];
list ROUND_TARGETS = [
    "STORE|STONE|NOTES|SNORE|TONES|STERN|TENOR|RENTS",
    "FLAME|FLEAS|MALES|MEALS|LAMES|FAME|SAME|SEAL",
    "CRUSH|CURES|USHER|RUSE|SURE|RUSH|HUES|SUCH"
];

// ─── Detected Link Numbers ───────────────────────────────────────────
list    g_letter_links; // link numbers of letter tile prims (in scan order)
integer g_display_link;
// Submit and Clear send MSG_SUBMIT / MSG_CLEAR themselves; no stored link needed.

// ─── Game State ──────────────────────────────────────────────────────
integer g_round;
integer g_active;
float   g_timeleft;
list    g_letters;  // uppercase single-char strings for current round
list    g_targets;  // uppercase target words for current round
list    g_revealed; // integer per target: 1 = found by any player
integer g_nfound;   // count of targets globally found

// ─── Per-Player Parallel Lists (indexed 0..n-1) ──────────────────────
list g_pk;     // string: agent UUID
list g_pname;  // string: display name
list g_pcur;   // string: word being typed
list g_pfound; // string: "|WORD|WORD|…|" sentinel set
list g_pscore; // integer: session score
list g_pperm;  // integer: 1 = experience perms granted

// ─── Experience Async Tracking ───────────────────────────────────────
list g_xh;   // pending handles (as strings)
list g_xop;  // operation descriptor per handle
integer g_has_exp;

// ─── HTML Escape ─────────────────────────────────────────────────────
string esc(string s) {
    s = llDumpList2String(llParseString2List(s, ["&"], []), "&amp;");
    s = llDumpList2String(llParseString2List(s, ["<"], []), "&lt;");
    return s;
}

// ─── Link Scanner ────────────────────────────────────────────────────
scanLinks() {
    g_letter_links = [];
    g_display_link = -1;
    integer n = llGetNumberOfPrims();
    integer i;
    for (i = 2; i <= n; i++) {
        string desc = llList2String(llGetLinkPrimitiveParams(i, [PRIM_DESC]), 0);
        if (desc == "letter")       g_letter_links += [i];
        else if (desc == "display") g_display_link  = i;
    }
}

// ─── Player Helpers ──────────────────────────────────────────────────
integer pidx(key k) {
    return llListFindList(g_pk, [(string)k]);
}

integer ensurePlayer(key k, string name) {
    integer i = pidx(k);
    if (i != -1) return i;
    if (llGetListLength(g_pk) >= MAX_PLAYERS) {
        llRegionSayTo(k, 0, "Game is full (" + (string)MAX_PLAYERS + " players max).");
        return -1;
    }
    g_pk     += [(string)k];
    g_pname  += [name];
    g_pcur   += [""];
    g_pfound += ["||"];
    g_pscore += [0];
    g_pperm  += [0];
    if (g_has_exp) llRequestExperiencePermissions(k);
    return llGetListLength(g_pk) - 1;
}

// ─── Word Helpers ────────────────────────────────────────────────────
integer canForm(string word) {
    integer i;
    for (i = 0; i < llStringLength(word); i++)
        if (llListFindList(g_letters, [llGetSubString(word, i, i)]) == -1) return FALSE;
    return TRUE;
}

integer playerFound(integer i, string word) {
    return llSubStringIndex(llList2String(g_pfound, i), "|" + word + "|") != -1;
}

recordFound(integer i, string word) {
    string f = llList2String(g_pfound, i);
    g_pfound = llListReplaceList(g_pfound, [f + word + "|"], i, i);
}

addScore(integer i, integer pts) {
    g_pscore = llListReplaceList(g_pscore, [llList2Integer(g_pscore, i) + pts], i, i);
}

echoWord(integer i) {
    key agent = (key)llList2String(g_pk, i);
    string cur = llList2String(g_pcur, i);
    if (cur == "") llRegionSayTo(agent, 0, "(word cleared)");
    else           llRegionSayTo(agent, 0, "[ " + cur + " ]");
}

// Whisper the current target word slots to one player — found words revealed,
// unfound shown as dash strings so length is visible. Call on round start and
// whenever a player touches the controller prim mid-game.
statusWhisper(key agent) {
    string s = "Targets (" + (string)g_nfound + "/" +
               (string)llGetListLength(g_targets) + " found):";
    integer i;
    for (i = 0; i < llGetListLength(g_targets); i++) {
        string w = llList2String(g_targets, i);
        if (llList2Integer(g_revealed, i)) s += "  " + w;
        else s += "  " + llGetSubString("----------------", 0, llStringLength(w) - 1);
    }
    llRegionSayTo(agent, 0, s);
}

// ─── Tile Display ────────────────────────────────────────────────────
setTiles(list letters, vector color, float alpha) {
    integer n    = llGetListLength(g_letter_links);
    if (n == 0) return;
    integer pool = llGetListLength(letters);
    list p;
    integer i;
    for (i = 0; i < n; i++) {
        // Tiles beyond the pool are dimmed so they're clearly inactive
        string  ch  = i < pool ? llList2String(letters, i) : "·";
        vector  col = i < pool ? color                      : <0.3, 0.3, 0.3>;
        float   al  = i < pool ? alpha                      : 0.3;
        if (i == 0) p  = [PRIM_TEXT, ch, col, al];
        else        p += [PRIM_LINK_TARGET, llList2Integer(g_letter_links, i),
                          PRIM_TEXT, ch, col, al];
    }
    llSetLinkPrimitiveParamsFast(llList2Integer(g_letter_links, 0), p);
}

// ─── HTML Builder ────────────────────────────────────────────────────
string buildHTML() {
    // Timer display
    string timestr;
    string statusblock;
    if (!g_active) {
        statusblock = "<p class='idle'>Touch any tile to start!</p>";
        timestr = "";
    } else {
        integer secs = (integer)g_timeleft;
        timestr = (string)(secs / 60) + ":" + llGetSubString("0" + (string)(secs % 60), -2, -1);
        statusblock = "<p class='tm'>" + timestr + "</p>" +
                      "<p class='sub'>Targets: " + (string)g_nfound + " / " +
                      (string)llGetListLength(g_targets) + " found</p>";
    }

    // Target word slots
    string wslots = "<div class='ws'>";
    integer i;
    integer nt = llGetListLength(g_targets);
    for (i = 0; i < nt; i++) {
        string w = llList2String(g_targets, i);
        if (llList2Integer(g_revealed, i))
            wslots += "<span class='w f'>" + w + "</span>";
        else
            wslots += "<span class='w'>" +
                      llGetSubString("----------------", 0, llStringLength(w) - 1) +
                      "</span>";
    }
    wslots += "</div>";

    // Player score table
    string rows = "";
    integer np = llGetListLength(g_pk);
    for (i = 0; i < np; i++) {
        string cur = llList2String(g_pcur, i);
        string td3 = cur != "" ? "<td class='c'>" + esc(cur) + "…</td>" : "<td></td>";
        rows += "<tr><td>" + esc(llList2String(g_pname, i)) + "</td><td>" +
                (string)llList2Integer(g_pscore, i) + "</td>" + td3 + "</tr>";
    }
    string table = np > 0
        ? "<table><tr><th>Player</th><th>Pts</th><th>Typing</th></tr>" + rows + "</table>"
        : "";

    return "<!DOCTYPE html><html><head><meta charset='utf-8'>" +
        "<meta http-equiv='refresh' content='3'>" +
        "<style>" +
        "*{box-sizing:border-box}" +
        "body{background:#111;color:#ddd;font:13px/1.4 sans-serif;padding:8px;margin:0}" +
        "h2{color:#fc0;margin:0 0 4px;font-size:15px}" +
        ".tm{font-size:30px;color:#4cf;font-weight:bold;margin:4px 0}" +
        ".sub{margin:0 0 6px;color:#aaa;font-size:12px}" +
        ".idle{color:#fa0;font-size:16px;margin:8px 0}" +
        ".ws{margin:4px 0 8px}" +
        ".w{display:inline-block;background:#222;padding:2px 8px;border-radius:3px;" +
           "margin:2px;font-size:12px;letter-spacing:2px;font-family:monospace}" +
        ".f{background:#143014;color:#8f8;letter-spacing:1px}" +
        "table{width:100%;border-collapse:collapse;margin-top:4px}" +
        "td,th{padding:3px 6px;font-size:12px;text-align:left}" +
        "tr:nth-child(even){background:#1a1a1a}" +
        ".c{color:#fa4;font-style:italic}" +
        "</style></head><body>" +
        "<h2>WORD GAME &bull; Round " + (string)(g_round + 1) + "</h2>" +
        statusblock + wslots + table +
        "</body></html>";
}

sendHTML() {
    llMessageLinked(LINK_SET, MSG_HTML, buildHTML(), NULL_KEY);
}

// ─── Round Management ────────────────────────────────────────────────
startRound() {
    integer n = llGetListLength(ROUND_LETTERS);
    g_round   = g_round % n;
    g_letters = llParseString2List(llList2String(ROUND_LETTERS, g_round), [" "], []);
    g_targets = llParseString2List(llList2String(ROUND_TARGETS, g_round), ["|"], []);
    g_revealed = [];
    g_nfound   = 0;
    integer i;
    for (i = 0; i < llGetListLength(g_targets); i++) g_revealed += [0];

    integer np = llGetListLength(g_pk);
    for (i = 0; i < np; i++) {
        g_pcur   = llListReplaceList(g_pcur,   [""],  i, i);
        g_pfound = llListReplaceList(g_pfound, ["||"], i, i);
    }

    g_active   = TRUE;
    g_timeleft = (float)GAME_SECS;
    llSetTimerEvent(1.0);
    setTiles(g_letters, <1, 1, 1>, 1.0);
    sendHTML();

    // Build public length hint: "8 · 6 · 5 · 4 · 5 · 6 · 5 · 6 letters"
    string lens = "";
    for (i = 0; i < llGetListLength(g_targets); i++) {
        if (i > 0) lens += " · ";
        lens += (string)llStringLength(llList2String(g_targets, i));
    }
    llSay(0, "== Round " + (string)(g_round + 1) + ": find " +
        (string)llGetListLength(g_targets) + " words (" + lens + " letters) in " +
        (string)(GAME_SECS / 60) + " min! ==");

    // Whisper the dash-length slots to each player already in the game
    for (i = 0; i < llGetListLength(g_pk); i++)
        statusWhisper((key)llList2String(g_pk, i));
}

endGame(string why) {
    g_active = FALSE;
    llSetTimerEvent(0.0);

    // Dim the tiles
    list dots;
    integer i;
    for (i = 0; i < llGetListLength(g_letter_links); i++) dots += ["·"];
    setTiles(dots, <0.4, 0.4, 0.4>, 0.5);

    integer np = llGetListLength(g_pk);
    integer best_score = 0;
    integer best_idx   = 0;
    for (i = 0; i < np; i++) {
        integer s = llList2Integer(g_pscore, i);
        if (s > best_score) { best_score = s; best_idx = i; }
    }

    if (np > 0) {
        llSay(0, "== Game over (" + why + ") — Winner: " +
            llList2String(g_pname, best_idx) + " with " + (string)best_score + " pts! ==");
        for (i = 0; i < np; i++) {
            if (llList2Integer(g_pperm, i)) {
                key ag = (key)llList2String(g_pk, i);
                key h = llReadKeyValue("score:" + (string)ag);
                g_xh  += [(string)h];
                g_xop += ["addscore:" + (string)ag + ":" + (string)llList2Integer(g_pscore, i)];
            }
        }
    }

    g_round++;
    sendHTML();
}

// ─── Word Submit ─────────────────────────────────────────────────────
handleSubmit(key agent, string name) {
    integer i = pidx(agent);
    if (i == -1) return;

    string word = llToUpper(llList2String(g_pcur, i));
    g_pcur = llListReplaceList(g_pcur, [""], i, i);

    if (llStringLength(word) < MIN_WORD) {
        llRegionSayTo(agent, 0, "Too short — need " + (string)MIN_WORD + "+ letters.");
        sendHTML(); return;
    }
    if (!canForm(word)) {
        llRegionSayTo(agent, 0, word + " uses letters not on the board.");
        sendHTML(); return;
    }
    if (playerFound(i, word)) {
        llRegionSayTo(agent, 0, "You already found " + word + "!");
        sendHTML(); return;
    }

    recordFound(i, word);

    integer tidx = llListFindList(g_targets, [word]);
    if (tidx != -1) {
        integer pts = llStringLength(word);
        addScore(i, pts);
        g_revealed = llListReplaceList(g_revealed, [1], tidx, tidx);
        g_nfound++;
        llSay(0, name + " found \"" + word + "\"! (+" + (string)pts + " pts)");
        if (g_nfound >= llGetListLength(g_targets)) { endGame("all words found"); return; }
    } else {
        addScore(i, 1);
        llRegionSayTo(agent, 0, "Bonus: " + word + " +1 pt!");
    }
    sendHTML();
}

// ════════════════════════════════════════════════════════════════════
default {
    state_entry() {
        g_round   = 0;
        g_active  = FALSE;
        g_has_exp = (llGetExperienceKey() != NULL_KEY);
        scanLinks();
        llSetText("WORD GAME\nTouch any tile or here to start!", <1, 0.9, 0>, 1.0);
        sendHTML(); // push idle screen to display prim
    }

    touch_start(integer n) {
        integer i;
        for (i = 0; i < n; i++) {
            key k = llDetectedKey(i);
            ensurePlayer(k, llDetectedName(i));
            if (g_active) statusWhisper(k); // mid-game touch = status reminder
        }
        if (!g_active) startRound();
    }

    link_message(integer sender, integer num, string str, key id) {
        if (num == MSG_LETTER && g_active) {
            list p = llParseString2List(str, ["|"], []);
            integer i = ensurePlayer((key)llList2String(p, 0), llList2String(p, 1));
            if (i == -1) return;
            string cur = llList2String(g_pcur, i);
            if (llStringLength(cur) < 20) {
                g_pcur = llListReplaceList(g_pcur, [cur + llList2String(p, 2)], i, i);
                echoWord(i);
                sendHTML();
            }
        } else if (num == MSG_SUBMIT && g_active) {
            list p = llParseString2List(str, ["|"], []);
            handleSubmit((key)llList2String(p, 0), llList2String(p, 1));
        } else if (num == MSG_CLEAR) {
            integer i = pidx((key)str);
            if (i != -1) {
                g_pcur = llListReplaceList(g_pcur, [""], i, i);
                echoWord(i);
                sendHTML();
            }
        }
    }

    timer() {
        g_timeleft -= 1.0;
        if ((integer)g_timeleft % 10 == 0) sendHTML();
        if (g_timeleft <= 0.0) endGame("time up");
    }

    experience_permissions(key agent) {
        integer i = pidx(agent);
        if (i == -1) return;
        g_pperm = llListReplaceList(g_pperm, [1], i, i);
        key h = llReadKeyValue("score:" + (string)agent);
        g_xh  += [(string)h];
        g_xop += ["loadscore:" + (string)agent];
    }

    experience_permissions_denied(key agent, integer reason) {
        llRegionSayTo(agent, 0, "Scores won't be saved to the global leaderboard (experience permission denied).");
    }

    dataserver(key qid, string data) {
        integer i = llListFindList(g_xh, [(string)qid]);
        if (i == -1) return;
        string op = llList2String(g_xop, i);
        g_xh  = llDeleteSubList(g_xh,  i, i);
        g_xop = llDeleteSubList(g_xop, i, i);

        list   parts = llParseString2List(op, [":"], []);
        string otype = llList2String(parts, 0);
        key   agent  = (key)llList2String(parts, 1);
        integer ok   = (llGetSubString(data, 0, 0) == "1");
        string  val  = llGetSubString(data, 2, -1);

        if (otype == "loadscore" && ok) {
            llRegionSayTo(agent, 0, "Welcome back! Lifetime score: " + val + " pts");
        } else if (otype == "addscore") {
            integer add = (integer)llList2String(parts, 2);
            if (ok) llUpdateKeyValue("score:" + (string)agent, (string)((integer)val + add), FALSE, "");
            else    llCreateKeyValue("score:" + (string)agent, (string)add);
        }
    }
}
