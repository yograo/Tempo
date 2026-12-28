// Shared by the owner editor and the public API, so previews match what the app receives.
import { icons } from "./challenge-model.js";
export { icons, exerciseIcons, exerciseIconGroups, matchesExerciseIcon } from "./challenge-model.js";

export interface RoutineStepInput { kind: "exercise" | "rest"; name: string; seconds: number; icon?: string }
export interface RoutineInput { name: string; summary: string; icon: string; steps: RoutineStepInput[] }
export interface PublishedRoutine extends RoutineInput { id: string; revision: number }
export interface RoutineCatalog { schemaVersion: 1; routines: PublishedRoutine[] }
export class RoutineValidationError extends Error {}

export const MAX_ROUTINES = 100;
export const MAX_STEPS = 60;
export const validRoutineId = (id: string) => /^[a-z0-9-]{1,80}$/.test(id);
const invalidText = /[\u0000-\u001f\u007f\uD800-\uDFFF]/u;

function text(value: unknown, label: string, min: number, max: number): string {
  if (typeof value !== "string" || invalidText.test(value) || Array.from(value.trim()).length < min || Array.from(value.trim()).length > max) {
    throw new RoutineValidationError(`${label} must be a single line of ${min === 0 ? "up to " : `${min}–`}${max} characters.`);
  }
  return value.trim();
}

export function parseRoutineInput(value: unknown): RoutineInput {
  if (!value || typeof value !== "object" || Array.isArray(value)) throw new RoutineValidationError("Supply a routine.");
  const input = value as Record<string, unknown>;
  const fields = ["name", "summary", "icon", "steps"];
  if (Object.keys(input).some(k => !fields.includes(k)) || fields.some(k => !(k in input))) {
    throw new RoutineValidationError("Supply exactly the supported routine fields.");
  }
  const name = text(input.name, "Name", 1, 80), summary = text(input.summary, "Description", 0, 500);
  if (!icons.includes(input.icon as string)) throw new RoutineValidationError("Choose a supported routine icon.");
  if (!Array.isArray(input.steps) || input.steps.length < 1 || input.steps.length > MAX_STEPS) {
    throw new RoutineValidationError(`Add 1–${MAX_STEPS} steps.`);
  }
  const steps = input.steps.map((raw: unknown, index): RoutineStepInput => {
    const label = `Step ${index + 1}`;
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) throw new RoutineValidationError(`${label} is invalid.`);
    const step = raw as Record<string, unknown>;
    if (Object.keys(step).some(k => !["kind", "name", "seconds", "icon"].includes(k))) throw new RoutineValidationError(`${label} has unsupported fields.`);
    if (step.kind !== "exercise" && step.kind !== "rest") throw new RoutineValidationError(`${label} must be an exercise or a rest.`);
    if (!Number.isInteger(step.seconds) || (step.seconds as number) < 1 || (step.seconds as number) > 3599) {
      throw new RoutineValidationError(`${label} must last 1–3,599 seconds.`);
    }
    const seconds = step.seconds as number;
    if (step.kind === "rest") {
      if ("icon" in step && step.icon !== undefined) throw new RoutineValidationError(`${label} is a rest and cannot have an icon.`);
      return { kind: "rest", name: text(step.name ?? "", `${label} name`, 0, 60), seconds };
    }
    if (!icons.includes(step.icon as string)) throw new RoutineValidationError(`${label} needs a supported icon.`);
    return { kind: "exercise", name: text(step.name, `${label} name`, 1, 60), seconds, icon: step.icon as string };
  });
  if (!steps.some(s => s.kind === "exercise")) throw new RoutineValidationError("Include at least one exercise.");
  return { name, summary, icon: input.icon as string, steps };
}

export function buildRoutine(id: string, revision: number, input: unknown): PublishedRoutine {
  return { id, revision, ...parseRoutineInput(input) };
}

export function validateRoutineCatalog(value: RoutineCatalog): void {
  if (!value || value.schemaVersion !== 1 || !Array.isArray(value.routines) || value.routines.length > MAX_ROUTINES ||
      new Set(value.routines.map(r => r.id)).size !== value.routines.length) throw new Error("Invalid routine catalog");
  for (const { id, revision, ...rest } of value.routines) {
    if (!validRoutineId(id) || !Number.isSafeInteger(revision) || revision < 1) throw new Error("Invalid routine definition");
    parseRoutineInput(rest);
  }
}

/** Moves a step by one position; out-of-range requests return the steps unchanged (never inserting holes). */
export function moveStep<T>(steps: readonly T[], index: number, delta: -1 | 1): T[] {
  const target = index + delta;
  if (!Number.isInteger(index) || index < 0 || index >= steps.length || target < 0 || target >= steps.length) return [...steps];
  const next = [...steps];
  [next[index], next[target]] = [next[target]!, next[index]!];
  return next;
}
