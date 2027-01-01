// Every sound in the game, made on the spot: there are no audio files. `open` makes the audio context, and is only
// called once the player has pressed something, as browsers ask.

// A pentatonic climb: any two of these sound well together, however close the trucks finish.
const TILL = [523.25, 587.33, 659.25, 783.99, 880, 1046.5, 1174.66, 1318.51];

export function createSound(open) {
  let ctx = null;
  let out;
  let motor;
  let hose;
  let muted = false;
  let sold = 0;
  let lastTill = -1;
  let lastSad = -1;

  function start() {
    sold = 0;
    if (muted) return;
    if (ctx) {
      ctx.resume?.();
      return;
    }
    try { ctx = open(); } catch { return; }
    ctx.resume?.()?.catch?.(() => {});
    const press = ctx.createDynamicsCompressor();
    out = ctx.createGain();
    out.gain.value = 0.55;
    out.connect(press).connect(ctx.destination);

    // The engine: two low notes a little apart, which beat against each other like a diesel.
    motor = ctx.createGain();
    motor.gain.value = 0;
    const muffle = ctx.createBiquadFilter();
    muffle.frequency.value = 260;
    for (const pitch of [54, 57.5]) {
      const osc = ctx.createOscillator();
      osc.type = 'sawtooth';
      osc.frequency.value = pitch;
      osc.connect(muffle);
      osc.start();
    }
    muffle.connect(motor).connect(out);

    // The pressure washer: a loop of noise with the low end taken off.
    hose = ctx.createGain();
    hose.gain.value = 0;
    const noise = ctx.createBuffer(1, ctx.sampleRate, ctx.sampleRate);
    const data = noise.getChannelData(0);
    for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
    const loop = ctx.createBufferSource();
    loop.buffer = noise;
    loop.loop = true;
    const hiss = ctx.createBiquadFilter();
    hiss.type = 'bandpass';
    hiss.frequency.value = 3200;
    hiss.Q.value = 0.6;
    loop.connect(hiss).connect(hose).connect(out);
    loop.start();
  }

  const ready = () => ctx !== null && !muted;
  function note(pitch, at, long, loud, type = 'triangle', to = pitch) {
    const t = ctx.currentTime + at;
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(pitch, t);
    if (to !== pitch) osc.frequency.exponentialRampToValueAtTime(to, t + long);
    gain.gain.setValueAtTime(0, t);
    gain.gain.linearRampToValueAtTime(loud, t + 0.008);
    gain.gain.exponentialRampToValueAtTime(0.0005, t + long);
    osc.connect(gain).connect(out);
    osc.start(t);
    osc.stop(t + long + 0.02);
  }
  const fade = (gain, to, over) => gain.gain.setTargetAtTime(to, ctx.currentTime, over);

  return {
    start,
    engine(on) { if (ctx) fade(motor, on && !muted ? 0.06 : 0, 0.15); },
    water(on) { if (ctx) fade(hose, on && !muted ? 0.16 : 0, 0.035); },
    /** A job done: the till rings a step higher as the week goes on, with a second bell for a returning customer. */
    paid(again) {
      if (!ready() || ctx.currentTime - lastTill < 0.05) return;
      lastTill = ctx.currentTime;
      const pitch = TILL[Math.min(TILL.length - 1, Math.floor(sold++ / 2))];
      note(pitch, 0, 0.32, 0.34);
      note(pitch * 2, 0.05, 0.24, 0.12, 'sine');
      if (again) note(pitch * 1.5, 0.09, 0.32, 0.2);
    },
    left() {
      if (!ready() || ctx.currentTime - lastSad < 0.15) return;
      lastSad = ctx.currentTime;
      note(330, 0, 0.34, 0.3, 'sine', 220);
    },
    missed() {
      if (!ready() || ctx.currentTime - lastSad < 0.15) return;
      lastSad = ctx.currentTime;
      note(165, 0, 0.18, 0.2, 'square', 150);
    },
    week(good) {
      if (!ready()) return;
      (good ? [392, 523.25, 659.25] : [392, 349.23, 293.66]).forEach((pitch, i) => note(pitch, i * 0.11, 0.5, 0.15));
    },
    ending(won) {
      if (!ready()) return;
      (won ? [392, 523.25, 659.25, 783.99, 659.25, 783.99, 1046.5] : [392, 369.99, 349.23, 261.63]).forEach((pitch, i) => note(pitch, i * (won ? 0.13 : 0.24), won && i === 6 ? 1.4 : 0.6, 0.2));
    },
    mute(on) {
      muted = on;
      if (!ctx) return;
      if (on) {
        fade(motor, 0, 0.02);
        fade(hose, 0, 0.02);
      }
    },
    pause(on) { if (ctx) (on ? ctx.suspend?.() : ctx.resume?.())?.catch?.(() => {}); },
  };
}
