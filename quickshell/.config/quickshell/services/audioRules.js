.pragma library

// Disabled sound devices (AudioService) as a WirePlumber config: each one's
// node gets node.disabled, so no app sees it, until it's enabled again.
// Only ALSA devices and Bluetooth outputs: other nodes (network sinks, EasyEffects)
// come from elsewhere and no monitor rule reaches them.
//
//   entries  [{ name, description, isSink }]: name is the PipeWire node.name

// A Bluetooth headset's mic (bluez_input.*) is a loopback WirePlumber adds,
// not a monitor node: no rule reaches it. bluetooth.autoswitch-to-headset-profile
// turns it off for every headset instead
function canDisable(name) {
    return /^(alsa_|bluez_output\.)/.test(name ?? "");
}

// WirePlumber's SPA-JSON wants strings quoted like JSON
function _rule(names) {
    const matches = names.map(n => `      { node.name = ${JSON.stringify(n)} }`).join("\n");
    return `  {\n    matches = [\n${matches}\n    ]\n    actions = { update-props = { node.disabled = true } }\n  }`;
}

function config(entries) {
    const names = entries.map(e => e.name).filter(canDisable);
    const alsa = names.filter(n => n.startsWith("alsa_"));
    const bluez = names.filter(n => n.startsWith("bluez_"));
    let out = "# Written by lyne's Sound page (audio.disabled in state.json): don't edit\n";
    if (alsa.length)
        out += `monitor.alsa.rules = [\n${_rule(alsa)}\n]\n`;
    if (bluez.length)
        out += `monitor.bluez.rules = [\n${_rule(bluez)}\n]\n`;
    return out;
}
