// Plays the PCM stream from audio.py. Loaded twice: by the page, and by the page
// again as the audio worklet.
if (globalThis.AudioWorkletProcessor) {
  const START = 0.12 * sampleRate; // buffered before playing, to ride out jitter
  const MAX = 0.35 * sampleRate; // beyond this, skip ahead to stay in sync
  registerProcessor('pcm', class extends AudioWorkletProcessor {
    chunks = []; offset = 0; buffered = 0; playing = false;
    constructor() {
      super();
      this.port.onmessage = ({ data }) => {
        this.chunks.push(data);
        this.buffered += data.length / 2;
        if (this.buffered > MAX) while (this.buffered > START) this.next();
      };
    }
    next() {
      this.buffered -= (this.chunks.shift().length - this.offset) / 2;
      this.offset = 0;
    }
    process(_, [[left, right]]) {
      if (this.buffered >= START) this.playing = true;
      for (let i = 0; this.playing && i < left.length; i++) {
        if (!this.chunks.length) { this.playing = false; break; }
        const chunk = this.chunks[0];
        left[i] = chunk[this.offset++] / 32768;
        right[i] = chunk[this.offset++] / 32768;
        this.buffered--;
        if (this.offset >= chunk.length) { this.chunks.shift(); this.offset = 0; }
      }
      return true;
    }
  });
} else {
  let context, port, streaming;
  const read = async (body) => {
    const reader = body.getReader();
    let rest = new Uint8Array(0);
    for (;;) {
      const { done, value } = await reader.read();
      if (done) return;
      // Network chunks can split a frame (2 channels x 2 bytes)
      const bytes = new Uint8Array(rest.length + value.length);
      bytes.set(rest);
      bytes.set(value, rest.length);
      const whole = bytes.length - (bytes.length % 4);
      rest = bytes.slice(whole);
      if (whole) port.postMessage(new Int16Array(bytes.buffer, 0, whole / 2));
    }
  };
  const stream = async () => {
    streaming = true;
    for (;;) {
      try {
        const response = await fetch('audio/');
        // The session is over or not ready. Wait for another tap: polling would
        // stop ShinyProxy going to sleep.
        if (!response.ok) break;
        await read(response.body);
      } catch {} // network trouble: retry
      await new Promise((resolve) => setTimeout(resolve, 2000));
    }
    streaming = false;
  };
  const start = async () => {
    context = new AudioContext({ sampleRate: 48000, latencyHint: 'interactive' });
    await context.audioWorklet.addModule('audio.js');
    const node = new AudioWorkletNode(context, 'pcm', { numberOfInputs: 0, outputChannelCount: [2] });
    node.connect(context.destination);
    port = node.port;
    stream();
  };
  // Browsers only allow sound after a tap or key press; iOS also pauses it when
  // the page is in the background
  const unlock = () => {
    if (!context) return start();
    if (context.state !== 'running') context.resume();
    if (port && !streaming) stream();
  };
  for (const type of ['pointerup', 'touchend', 'keydown']) {
    addEventListener(type, unlock, { capture: true, passive: true });
  }
}
