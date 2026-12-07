// Shared by the owner editor and the API, so previews use the published schedule.
import { exerciseIcons } from "./exercise-icons.js";
export { exerciseIcons, exerciseIconGroups } from "./exercise-icons.js";

export function matchesExerciseIcon(icon: typeof exerciseIcons[number], query: string): boolean {
  const key = (value: string) => value.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase().replace(/[^\p{L}\p{N}]/gu, "");
  const term = key(query);
  return !term || [icon.title, ...icon.keywords].some(value => key(value).includes(term));
}
export interface Challenge {
  id: string; revision: number; name: string; exerciseName: string; summary: string; icon: string;
  daySeconds: number[]; badgeDays: number[];
}
export interface ChallengeInput {
  name: string; exerciseName: string; summary: string; icon: string; days: number;
  startSeconds: number; maximumSeconds: number; stepSeconds?: number; plateauDays: number; badgeDays: number[];
}
export const icons = ["intervals", "strength", "running", "cycling", "yoga", "stretching", "walking", "core", "swimming", "boxing", "dance", "jumpRope", ...exerciseIcons.map(icon => icon.id)];
export class ChallengeValidationError extends Error {}

/** The final plateauDays days, and only those days, reach the maximum. */
export function progression(days: number, start: number, maximum: number, plateauDays: number, stepSeconds = 1): number[] {
  if (![days, start, maximum, plateauDays].every(Number.isInteger) || days < 2 || days > 366 ||
      start < 1 || maximum > 3599 || start >= maximum || plateauDays < 1 || plateauDays >= days) {
    throw new ChallengeValidationError("Use 2–366 days, a starting time below the maximum (1–3,599 seconds), and at least one ramp day before the final hold.");
  }
  if (!Number.isInteger(stepSeconds) || stepSeconds < 1 || stepSeconds > 3599) {
    throw new ChallengeValidationError("Step time must be a whole number of seconds from 1 to 3,599.");
  }
  const rampDays = days - plateauDays;
  const steps = Math.ceil((maximum - start) / stepSeconds);
  // Spread complete steps across the ramp. Repeated targets keep the maximum
  // on the final plateau; a non-divisible last step is capped at the maximum.
  return Array.from({ length: days }, (_, index) => index >= rampDays ? maximum :
    start + Math.floor(steps * index / rampDays) * stepSeconds);
}

export function parseChallengeInput(value: unknown): ChallengeInput {
  if (!value || typeof value !== "object" || Array.isArray(value)) throw new ChallengeValidationError("Supply a challenge.");
  const input = value as Record<string, unknown>;
  const fields = ["name", "exerciseName", "summary", "icon", "days", "startSeconds", "maximumSeconds", "plateauDays", "badgeDays"];
  if (Object.keys(input).some(k => !fields.includes(k) && k !== "stepSeconds") || fields.some(k => !(k in input))) {
    throw new ChallengeValidationError("Supply exactly the supported challenge fields.");
  }
  const text = (key: string, max: number) => {
    const value = input[key];
    if (typeof value !== "string" || /[\u0000-\u001f\u007f\uD800-\uDFFF]/u.test(value) || !value.trim() || Array.from(value.trim()).length > max) {
      throw new ChallengeValidationError(`${key === "exerciseName" ? "Exercise name" : key === "name" ? "Name" : "Description"} must be a single line of 1–${max} characters.`);
    }
    return value.trim();
  };
  const name = text("name", 120), exerciseName = text("exerciseName", 120), summary = text("summary", 1000);
  if (!icons.includes(input.icon as string)) throw new ChallengeValidationError("Choose a supported activity icon.");
  const { days, startSeconds, maximumSeconds, plateauDays } = input as unknown as ChallengeInput;
  const stepSeconds = input.stepSeconds === undefined ? 1 : input.stepSeconds as number;
  progression(days, startSeconds, maximumSeconds, plateauDays, stepSeconds);
  if (!Array.isArray(input.badgeDays) || input.badgeDays.length > 30 ||
      input.badgeDays.some(d => !Number.isInteger(d) || d < 1 || d > days) || new Set(input.badgeDays).size !== input.badgeDays.length) {
    throw new ChallengeValidationError("Badge milestones must be unique day numbers within the challenge (up to 30 badges).");
  }
  return { name, exerciseName, summary, icon: input.icon as string, days, startSeconds, maximumSeconds, stepSeconds, plateauDays,
    badgeDays: [...input.badgeDays as number[]].sort((a, b) => a - b) };
}

export function buildChallenge(id: string, revision: number, input: ChallengeInput): Challenge {
  const value = parseChallengeInput(input);
  return { id, revision, name: value.name, exerciseName: value.exerciseName, summary: value.summary, icon: value.icon,
    daySeconds: progression(value.days, value.startSeconds, value.maximumSeconds, value.plateauDays, value.stepSeconds), badgeDays: value.badgeDays };
}
