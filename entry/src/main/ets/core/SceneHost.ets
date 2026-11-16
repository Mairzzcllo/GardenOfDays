import { Scene } from '@kit.ArkGraphics3D';

export class SceneHost {
  private static shared: SceneHost | null = null;
  private listener: ((scene: Scene | null) => void) | null = null;
  private currentScene: Scene | null = null;

  static getInstance(): SceneHost {
    if (SceneHost.shared === null) {
      SceneHost.shared = new SceneHost();
    }
    return SceneHost.shared;
  }

  setListener(listener: ((scene: Scene | null) => void) | null): void {
    this.listener = listener;
    if (listener !== null) {
      listener(this.currentScene);
    }
  }

  attach(scene: Scene | null): void {
    this.currentScene = scene;
    if (this.listener !== null) {
      this.listener(scene);
    }
  }

  get scene(): Scene | null {
    return this.currentScene;
  }
}
