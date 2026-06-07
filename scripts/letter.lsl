// Word Game — Letter Tile Script
// Place in every letter tile prim. Set prim Description to "letter".
//
// On touch, reads this prim's own floating text to get the current letter
// and forwards it to the root controller. No stored state needed — the
// controller owns all letter assignments via llSetLinkPrimitiveParamsFast.

integer MSG_LETTER = 100;

default {
    touch_start(integer n) {
        // Read own PRIM_TEXT: returns [text_string, color_vector, alpha_float]
        string letter = llList2String(llGetPrimitiveParams([PRIM_TEXT]), 0);

        // Ignore clicks when unassigned (game not started)
        if (letter == "" || letter == "·") return;

        integer i;
        for (i = 0; i < n; i++) {
            llMessageLinked(LINK_ROOT, MSG_LETTER,
                (string)llDetectedKey(i) + "|" + llDetectedName(i) + "|" + letter,
                NULL_KEY);
        }
    }
}
