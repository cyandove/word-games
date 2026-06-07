// Word Game — Display / MOAP Scoreboard Script
// Place in the display board prim. Set prim Description to "display".
//
// Runs an in-world HTTP server (llRequestURL) and shows the result on
// face 0 of this prim via MOAP (Media On A Prim). The controller sends
// updated HTML on every game event; the page auto-refreshes every 3s
// so each viewer stays current without needing server-push.
//
// Face to use: face 0 (the "bottom" face of a default cube). Orient the
// display prim so face 0 faces the players — rotate it 90° so the flat
// face points outward if using a thin box panel.

integer MSG_HTML = 200;
integer MEDIA_FACE = 0;

string g_url;
string g_html = "<!DOCTYPE html><html><head><meta charset='utf-8'>" +
    "<meta http-equiv='refresh' content='3'>" +
    "<style>body{background:#111;color:#aaa;font:14px sans-serif;" +
    "display:flex;align-items:center;justify-content:center;height:100vh;margin:0}" +
    "</style></head><body><p>Connecting…</p></body></html>";

requestURL() {
    llReleaseURL(g_url);
    g_url = "";
    llRequestURL();
}

applyMedia() {
    if (g_url == "") return;
    llSetPrimMediaParams(MEDIA_FACE, [
        PRIM_MEDIA_CURRENT_URL,        g_url,
        PRIM_MEDIA_HOME_URL,           g_url,
        PRIM_MEDIA_AUTO_PLAY,          TRUE,
        PRIM_MEDIA_AUTO_SCALE,         TRUE,
        PRIM_MEDIA_FIRST_CLICK_INTERACT, FALSE
    ]);
}

default {
    state_entry() {
        llSetText("", <0,0,0>, 0.0); // no floating text — MOAP is the display
        requestURL();
    }

    on_rez(integer start_param) {
        requestURL();
    }

    changed(integer c) {
        if (c & (CHANGED_REGION | CHANGED_REGION_START))
            requestURL();
    }

    http_request(key id, string method, string body) {
        if (method == URL_REQUEST_GRANTED) {
            g_url = body;
            applyMedia();
        } else if (method == URL_REQUEST_DENIED) {
            llOwnerSay("[WordGame display] URL request denied: " + body +
                       ". HTTP-in quota may be exhausted — try resetting the script.");
        } else {
            // Any HTTP method from the viewer — serve the cached page
            llHTTPResponse(id, 200, g_html);
        }
    }

    link_message(integer sender, integer num, string str, key id) {
        if (num == MSG_HTML) {
            g_html = str;
            // Viewers poll via their own auto-refresh; no action needed here.
            // applyMedia() would force a reload but causes flicker — skip it.
        }
    }
}
