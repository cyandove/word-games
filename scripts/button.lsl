// Word Game — Button Script
// Place in the Submit and Clear button prims.
// Set prim Description to "submit" or "clear" to control behaviour.
//
// Both buttons read their own description at touch time so a single
// script copy handles both roles — just set the description differently.

integer MSG_SUBMIT = 101;
integer MSG_CLEAR  = 102;

default {
    state_entry() {
        string role = llGetObjectDesc();
        if (role == "submit")
            llSetText("SUBMIT\n[click to guess word]", <0.2, 1.0, 0.3>, 1.0);
        else if (role == "clear")
            llSetText("CLEAR\n[click to erase]", <1.0, 0.4, 0.2>, 1.0);
    }

    touch_start(integer n) {
        string role = llGetObjectDesc();
        integer i;
        for (i = 0; i < n; i++) {
            key k = llDetectedKey(i);
            if (role == "submit")
                llMessageLinked(LINK_ROOT, MSG_SUBMIT,
                    (string)k + "|" + llDetectedName(i), NULL_KEY);
            else if (role == "clear")
                llMessageLinked(LINK_ROOT, MSG_CLEAR,
                    (string)k, NULL_KEY);
        }
    }
}
