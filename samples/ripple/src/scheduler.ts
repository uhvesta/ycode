export interface Scheduler {
  schedule(task: () => void): void;
}

export const microtask: Scheduler = {
  schedule: (task) => queueMicrotask(task),
};

export function batch(scheduler: Scheduler | undefined, task: () => void): void {
  if (scheduler) scheduler.schedule(task);
  else task();
}
