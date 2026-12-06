import { CreateAudioEngineAsync, CreateSoundAsync, type Scene, type StaticSound } from "@babylonjs/core";
import workshop from "./assets/audio/workshop.wav";
import hammer from "./assets/audio/hammer.wav";
import hammerAlt from "./assets/audio/hammer-alt.wav";
import forgeSuccess from "./assets/audio/forge-success.wav";
import forgeDamage from "./assets/audio/forge-damage.wav";
import forgeBreak from "./assets/audio/forge-break.wav";
import equip from "./assets/audio/equip.wav";
import smelt from "./assets/audio/smelt.mp3";
import upgrade from "./assets/audio/upgrade.mp3";
import stone from "./assets/audio/stone.mp3";
import collect from "./assets/audio/collect.mp3";

const clips = {
  workshop: { url: workshop, volume: 0.29 },
  hammer: { url: hammer, volume: 0.55 },
  hammerAlt: { url: hammerAlt, volume: 0.52 },
  forgeSuccess: { url: forgeSuccess, volume: 0.48 },
  forgeDamage: { url: forgeDamage, volume: 0.5 },
  forgeBreak: { url: forgeBreak, volume: 0.5 },
  equip: { url: equip, volume: 0.4 },
  smelt: { url: smelt, volume: 0.38 },
  upgrade: { url: upgrade, volume: 0.45 },
  stone: { url: stone, volume: 0.45 },
  collect: { url: collect, volume: 0.34 },
};

type Cue = keyof typeof clips;

export function createProjectAudio(scene: Scene) {
  const sounds = new Map<string, StaticSound>();
  let disposed = false;
  let started = false;
  let unlockPending = false;
  let engine: Awaited<ReturnType<typeof CreateAudioEngineAsync>> | undefined;

  function startMusic() {
    const music = sounds.get("workshop");
    if (started || disposed || !music || engine?.state !== "running") return;
    music.play();
    started = true;
  }

  function unlock() {
    if (!engine || disposed || unlockPending) return;
    if (engine.state === "running") {
      startMusic();
      return;
    }
    unlockPending = true;
    void engine.unlockAsync().then(startMusic, () => {}).finally(() => { unlockPending = false; });
  }

  window.addEventListener("pointerdown", unlock, true);
  window.addEventListener("keydown", unlock, true);
  scene.onDisposeObservable.addOnce(() => {
    disposed = true;
    window.removeEventListener("pointerdown", unlock, true);
    window.removeEventListener("keydown", unlock, true);
    sounds.clear();
    engine?.dispose();
  });

  void CreateAudioEngineAsync({ disableDefaultUI: true }).then(async (audio) => {
    if (disposed) {
      audio.dispose();
      return;
    }
    engine = audio;
    await Promise.all(Object.entries(clips).map(async ([name, { url, volume }]) => {
      try {
        const sound = await CreateSoundAsync(name, url, { volume, loop: name === "workshop", maxInstances: 1 }, audio);
        if (disposed) {
          sound.dispose();
          return;
        }
        sounds.set(name, sound);
        if (name === "workshop") startMusic();
      } catch (error) {
        if (!disposed) console.warn("无法加载音频", name, error);
      }
    }));
  }).catch((error) => { if (!disposed) console.warn("无法初始化模拟器音频", error); });

  return (cue: Exclude<Cue, "workshop">) => {
    startMusic();
    if (engine?.state === "running") sounds.get(cue)?.play();
  };
}
