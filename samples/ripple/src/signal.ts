import { batch, type Scheduler } from "./scheduler.js";

/** Reads a value, and runs again whenever that value changes. */
export type Reader<T> = () => T;

export interface Signal<T> {
  readonly value: T;
  set(next: T | ((previous: T) => T)): void;
  subscribe(listener: (value: T) => void): () => void;
}

export interface SignalOptions<T> {
  name?: string;
  equals?: (a: T, b: T) => boolean;
  scheduler?: Scheduler;
}

const MAX_DEPTH = 100;
let current: Computation | undefined;

export class CycleError extends Error {
  constructor(readonly path: readonly string[]) {
    super(`signals form a cycle: ${path.join(" → ")}`);
    this.name = "CycleError";
  }
}

class Computation {
  readonly sources = new Set<Source<unknown>>();
  depth = 0;

  constructor(
    private readonly run: () => void,
    readonly name: string,
  ) {}

  execute(): void {
    if (++this.depth > MAX_DEPTH) {
      throw new CycleError([...this.sources].map((s) => s.name));
    }
    const previous = current;
    current = this;
    try {
      this.run();
    } finally {
      current = previous;
      this.depth--;
    }
  }
}

class Source<T> implements Signal<T> {
  private readonly listeners = new Set<(value: T) => void>();
  private readonly observers = new Set<Computation>();
  readonly name: string;

  constructor(private latest: T, private readonly options: SignalOptions<T> = {}) {
    this.name = options.name ?? "signal";
  }

  get value(): T {
    if (current) {
      this.observers.add(current);
    }
    return this.latest;
  }

  set(next: T | ((previous: T) => T)): void {
    const value = next instanceof Function ? next(this.latest) : next;
    const same = this.options.equals ?? Object.is;
    if (same(this.latest, value)) return;
    this.latest = value;
    batch(this.options.scheduler, () => {
      for (const observer of this.observers) observer.execute();
      for (const listener of this.listeners) listener(value);
    });
  }

  subscribe(listener: (value: T) => void): () => void {
    this.listeners.add(listener);
    return () => void this.listeners.delete(listener);
  }
}

export function signal<T>(initial: T, options?: SignalOptions<T>): Signal<T> {
  return new Source(initial, options);
}

/** Derives a value from other signals and caches it until one changes. */
export const computed = <T>(read: Reader<T>): Reader<T> => {
  const cell = signal(undefined as T);
  new Computation(() => cell.set(read()), "computed").execute();
  return () => cell.value;
};
