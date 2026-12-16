extends RefCounted
## Navigateur : le même synthé que audio.gd, mais dans un AudioWorklet (fil audio du navigateur).
## Dans la version web de Godot (sans threads), le son est calculé sur le même fil que l'image :
## au moindre ralentissement il se hache et grésille. Ici il ne dépend plus des images ;
## le jeu n'envoie que l'état (vitesse, moteur, vent, radio...) et les événements (pas, portières).

const SOURCE := """
const RATE = 22050;
const CHORDS = [[220.0, 261.63, 329.63], [174.61, 220.0, 261.63], [130.81, 164.81, 196.0], [196.0, 246.94, 293.66]];
const ARP = [0, 1, 2, 1, 2, 0];
const NOTE_LEN = 0.42;
const TAU = Math.PI * 2;
const fmod = (a, b) => a - b * Math.floor(a / b);
const lerp = (a, b, t) => a + (b - a) * t;

class SnowTaxi extends AudioWorkletProcessor {
  constructor() {
    super();
    this.p = {speed: 0, engine: 0, wind: 0.3, radio: '', fan: 0, outside: 0, volume: 0.5};
    this.s = {phase: 0, wind: 0, wind2: 0, fan: 0, t: 0, stat: 0, noteT: 0, noteI: 0, noteF: 220, noteP: 0, bassP: 0,
      lost: 0, sweepP: 0, engG: 1, lp1: 0, lp2: 0, beepP: 0, fanG: 0, radioG: 0, out: 0, radioLp: 0, stepAge: 9, stepLp: 0, clickAge: 9, slamAge: 9};
    this.echo = new Float32Array(Math.floor(0.33 * RATE));
    this.echoI = 0;
    this.acc = 0; this.prev = 0; this.cur = 0;
    this.port.onmessage = (e) => {
      const m = e.data;
      if (m.params) Object.assign(this.p, m.params);
      if (m.ev === 'step') this.s.stepAge = 0;
      if (m.ev === 'open') this.s.clickAge = 0;
      if (m.ev === 'slam') this.s.slamAge = 0;
      if (m.ev === 'burst') this.s.stat = Math.max(this.s.stat, m.d);
    };
  }
  next() {
    const p = this.p, s = this.s, dt = 1 / RATE;
    s.t += dt;
    s.stat = Math.max(0, s.stat - dt);
    const n = Math.random() * 2 - 1;
    s.out += (p.outside - s.out) * 0.0004;
    const load = Math.min(Math.abs(p.speed) / 20, 1);
    s.phase = fmod(s.phase + (26 + Math.abs(p.speed) * 2.8) * dt, 1);
    let engine = 0;
    s.engG += ((p.engine ? 1 : 0) - s.engG) * 0.0006;
    if (s.engG > 0.001) {
      const pulse = Math.exp(-s.phase * 7) - 0.14 + n * 0.25 * Math.exp(-s.phase * 12);
      const a = 1 - Math.exp(-TAU * (260 + 520 * load) * dt);
      s.lp1 += (pulse - s.lp1) * a;
      s.lp2 += (s.lp1 - s.lp2) * a;
      engine = (s.lp2 * 0.55 + Math.sin(TAU * s.phase) * 0.05) * (0.75 + 0.5 * load) * s.engG;
    }
    s.wind = s.wind * 0.996 + n * 0.004;
    s.wind2 = s.wind2 * 0.9 + n * 0.1;
    const wind = (s.wind * 3.5 + s.wind2 * 0.03) * (0.35 + p.wind * 1.1);
    s.fanG += (p.fan * 0.035 - s.fanG) * 0.0005;
    s.fan = s.fan * 0.85 + n * 0.15;
    let out = engine * lerp(1, 0.55, s.out) + wind * lerp(0.45, 1.35, s.out) + s.fan * s.fanG * 2.8 * (1 - s.out);
    const musicOn = p.radio === 'music', lostOn = p.radio === 'static';
    s.radioG += ((musicOn || lostOn ? 1 : 0) - s.radioG) * 0.001;
    if (s.radioG > 0.001) {
      let r = 0;
      if (musicOn) {
        s.noteT += dt;
        const chordOf = (i) => CHORDS[Math.floor(i / ARP.length) % CHORDS.length];
        if (s.noteT >= NOTE_LEN) {
          s.noteT = 0; s.noteI += 1;
          s.noteF = chordOf(s.noteI)[ARP[s.noteI % ARP.length]] * (s.noteI % 12 >= 6 ? 2 : 1);
        }
        s.noteP = fmod(s.noteP + s.noteF * dt, 1);
        const env = Math.exp(-s.noteT * 4);
        let tone = (Math.sin(TAU * s.noteP) + 0.25 * Math.sin(3 * TAU * s.noteP)) * env * 0.05;
        s.bassP = fmod(s.bassP + chordOf(s.noteI)[0] * 0.5 * dt, 1);
        tone += Math.sin(TAU * s.bassP) * 0.02;
        const echoed = this.echo[this.echoI];
        this.echo[this.echoI] = tone + echoed * 0.45;
        this.echoI = (this.echoI + 1) % this.echo.length;
        r = tone + echoed * 0.5 + n * 0.004;
      } else if (lostOn) {
        s.lost = s.lost * 0.7 + n * 0.3;
        s.sweepP = fmod(s.sweepP + (260 + 140 * Math.sin(s.t * 0.23)) * dt, 1);
        r = s.lost * 0.05 + Math.sin(TAU * s.sweepP) * 0.012 * (0.5 + 0.5 * Math.sin(s.t * 0.7));
        if (fmod(s.t, 4.3) < 0.6 && fmod(s.t * 6, 1) < 0.5) {
          s.beepP = fmod(s.beepP + 880 * dt, 1);
          r += Math.sin(TAU * s.beepP) * 0.015;
        }
      }
      s.radioLp += (r - s.radioLp) * lerp(1, 0.12, s.out);
      out += s.radioLp * s.radioG * lerp(1, 0.35, s.out);
    }
    if (s.stepAge < 0.2) {
      s.stepAge += dt;
      let crunch = n * Math.exp(-s.stepAge * 22);
      if (Math.random() < 0.06) crunch += (Math.random() * 2 - 1) * Math.exp(-s.stepAge * 12);
      s.stepLp += (crunch - s.stepLp) * 0.35;
      out += s.stepLp * 1.4;
    }
    if (s.clickAge < 0.08) {
      s.clickAge += dt;
      out += (n * 0.5 + (fmod(s.clickAge * 900, 1) < 0.5 ? 0.4 : -0.4)) * Math.exp(-s.clickAge * 70) * 0.35;
    }
    if (s.slamAge < 0.5) {
      s.slamAge += dt;
      out += Math.sin(TAU * 62 * s.slamAge) * Math.exp(-s.slamAge * 11) * 0.55 + n * Math.exp(-s.slamAge * 45) * 0.3;
    }
    if (s.stat > 0) out += n * 0.12 * Math.min(s.stat, 1) * (0.6 + 0.4 * Math.sin(s.t * 60));
    return out;
  }
  process(inputs, outputs) {
    const ch = outputs[0];
    const step = RATE / sampleRate;           // synthé à 22 050 Hz, interpolé vers la fréquence du navigateur
    const vol = this.p.volume;
    for (let i = 0; i < ch[0].length; i++) {
      this.acc += step;
      while (this.acc >= 1) { this.acc -= 1; this.prev = this.cur; this.cur = this.next(); }
      const v = Math.tanh((this.prev + (this.cur - this.prev) * this.acc) * vol * 1.2) / 1.2;   // jamais d'écrêtage dur
      for (let c = 0; c < ch.length; c++) ch[c][i] = v;
    }
    return true;
  }
}
registerProcessor('snow-taxi', SnowTaxi);
"""

## Crée le contexte audio et le worklet ; le son démarre au premier toucher / clic / touche.
static func start() -> void:
	JavaScriptBridge.eval("""(function(){
		if (window.__snowAudio) return;
		var A = window.__snowAudio = {node: null, pending: [], ctx: null};
		var src = %s;
		A.send = function(m){ if (A.node) A.node.port.postMessage(m); else if (m.ev) A.pending.push(m); else A.last = m; };
		function boot(){
			if (A.ctx) { if (A.ctx.state !== 'running') A.ctx.resume(); return; }
			var C = window.AudioContext || window.webkitAudioContext; if (!C) return;
			A.ctx = new C({latencyHint: 'playback'});
			var url = URL.createObjectURL(new Blob([src], {type: 'application/javascript'}));
			A.ctx.audioWorklet.addModule(url).then(function(){
				A.node = new AudioWorkletNode(A.ctx, 'snow-taxi', {numberOfInputs: 0, outputChannelCount: [2]});
				A.node.connect(A.ctx.destination);
				if (A.last) A.node.port.postMessage(A.last);
				A.pending.forEach(function(m){ A.node.port.postMessage(m); }); A.pending = [];
			});
			A.ctx.resume();
		}
		['pointerdown', 'touchend', 'keydown', 'mousedown'].forEach(function(t){ window.addEventListener(t, boot, true); });
		document.addEventListener('visibilitychange', function(){
			if (!A.ctx) return; if (document.hidden) A.ctx.suspend(); else A.ctx.resume(); });
		boot();
	})()""" % JSON.stringify(SOURCE), true)

static func params(speed: float, engine_on: bool, wind: float, radio: String, fan: int, outside: bool) -> void:
	JavaScriptBridge.eval("window.__snowAudio&&window.__snowAudio.send({params:{speed:%.2f,engine:%d,wind:%.2f,radio:'%s',fan:%d,outside:%d}})"
			% [speed, int(engine_on), wind, radio.c_escape(), fan, int(outside)], true)

static func event(name: String, duration := 0.0) -> void:
	JavaScriptBridge.eval("window.__snowAudio&&window.__snowAudio.send({ev:'%s',d:%.2f})" % [name, duration], true)
