const test = require("node:test");
const assert = require("node:assert/strict");
const { load } = require("./load");

const A = load("services/audioRules.js");

test("only ALSA and Bluetooth nodes can be disabled", () => {
    assert.equal(A.canDisable("alsa_output.pci-0000_00_1f.3.iec958-stereo"), true);
    assert.equal(A.canDisable("bluez_output.40_ED_98_18_72_61.1"), true);
    assert.equal(A.canDisable("bluez_input.40:ED:98:18:72:61"), false);
    assert.equal(A.canDisable("easyeffects_sink"), false);
    assert.equal(A.canDisable(undefined), false);
});

test("nothing disabled writes no rules", () => {
    assert.doesNotMatch(A.config([]), /rules/);
});

test("each monitor gets its own nodes, quoted", () => {
    const out = A.config([
        { name: "alsa_output.hdmi", isSink: true },
        { name: "bluez_output.40_ED.1", isSink: true },
        { name: "easyeffects_sink", isSink: true }
    ]);
    assert.match(out, /monitor\.alsa\.rules = \[[^\]]*node\.name = "alsa_output\.hdmi"/);
    assert.match(out, /monitor\.bluez\.rules = \[[^\]]*node\.name = "bluez_output\.40_ED\.1"/);
    assert.doesNotMatch(out, /easyeffects/);
    assert.match(out, /node\.disabled = true/);
});
