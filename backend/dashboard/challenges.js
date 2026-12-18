import { parseChallengeInput, buildChallenge, icons, exerciseIcons, exerciseIconGroups, matchesExerciseIcon } from "/challenge-model.js";
const $ = id => document.getElementById(id);
const node = (tag, className, text) => {
  const el = document.createElement(tag);
  if (className) el.className = className;
  if (text !== undefined) el.textContent = text;
  return el;
};
const initialInput = () => ({ name: "", exerciseName: "", summary: "", icon: "strength", days: 30, startSeconds: 10,
  maximumSeconds: 60, stepSeconds: 5, plateauDays: 10, badgeDays: [1, 10, 20, 30] });
const labels = { name: "Challenge name", exerciseName: "Exercise name", summary: "Short description", icon: "Activity icon",
  days: "Number of days", startSeconds: "Starting time (seconds)", maximumSeconds: "Maximum time (seconds)",
  stepSeconds: "Step time (seconds)", plateauDays: "Final days at maximum", badgeDays: "Badge days" };
const duration = seconds => seconds >= 60 && seconds % 60 === 0 ? `${seconds / 60} min` : `${seconds}s`;
const iconTitle = id => exerciseIcons.find(icon => icon.id === id)?.title ?? (id === "jumpRope" ? "Jump rope" : id[0].toUpperCase() + id.slice(1));
let spritePromise;
function ensureIconSprite() {
  // Keep public artwork in memory across filtering and editor refreshes. Safari
  // re-fetches external <use> references when their DOM is rebuilt with no-store.
  spritePromise ??= (async () => {
    const response = await fetch("/exercise-icons.svg", { cache: "no-store", credentials: "omit", redirect: "error" });
    if (!response.ok) return false;
    const bytes = await response.arrayBuffer(); if (bytes.byteLength > 262144) return false;
    const text = new TextDecoder().decode(bytes); if (text.includes("<!DOCTYPE")) return false;
    const parsed = new DOMParser().parseFromString(text, "image/svg+xml");
    const root = parsed.documentElement;
    const tags = new Set(["svg", "defs", "g", "path", "circle"]);
    const attributes = new Set(["xmlns", "id", "d", "fill", "stroke", "stroke-width", "stroke-linecap", "stroke-linejoin", "cx", "cy", "r"]);
    const ids = new Set(exerciseIcons.map(icon => icon.id));
    const found = new Set();
    for (const element of [root, ...root.querySelectorAll("*")]) {
      if (element.namespaceURI !== "http://www.w3.org/2000/svg" || !tags.has(element.localName)) return false;
      for (const attribute of element.attributes) {
        if (!attributes.has(attribute.name)) return false;
        if (["fill", "stroke"].includes(attribute.name) && !["none", "currentColor"].includes(attribute.value)) return false;
      }
      if (element.id) {
        if (element.localName !== "g" || !ids.has(element.id) || found.has(element.id)) return false;
        found.add(element.id); element.id = `tempo-exercise-${element.id}`;
      }
    }
    if (root.localName !== "svg" || found.size !== ids.size) return false;
    const sprite = document.importNode(root, true);
    sprite.classList.add("exercise-icon-definitions"); sprite.setAttribute("aria-hidden", "true"); sprite.setAttribute("focusable", "false");
    document.body.append(sprite); return true;
  })().catch(() => false);
  return spritePromise;
}
function iconImage(id, size = 36) {
  const icon = exerciseIcons.find(icon => icon.id === id);
  if (!icon) return undefined;
  const image = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  image.classList.add("exercise-glyph"); image.setAttribute("viewBox", icon.viewBox);
  image.setAttribute("width", String(size)); image.setAttribute("height", String(size));
  image.setAttribute("aria-hidden", "true"); image.setAttribute("focusable", "false");
  const use = document.createElementNS("http://www.w3.org/2000/svg", "use");
  use.setAttribute("href", `#tempo-exercise-${icon.id}`); image.append(use);
  ensureIconSprite();
  return image;
}

function addIconChoices(field, input) {
  const preview = node("div", "selected-exercise-icon");
  const details = node("details", "exercise-icon-browser");
  details.append(node("summary", "", `Browse ${exerciseIcons.length} exercise icons`));
  const filters = node("div", "exercise-icon-filters");
  const searchLabel = node("label", "", "Search exercise icons"); searchLabel.htmlFor = "exercise-icon-search";
  const search = node("input"); search.id = "exercise-icon-search"; search.type = "search";
  search.placeholder = "Name or keyword, such as abs or dumbbell"; search.autocomplete = "off";
  const categoryLabel = node("label", "", "Category"); categoryLabel.htmlFor = "exercise-icon-category";
  const category = node("select"); category.id = "exercise-icon-category";
  const all = node("option", "", "All exercises"); all.value = ""; category.append(all);
  for (const group of exerciseIconGroups.filter(group => group !== "Activities")) {
    const option = node("option", "", group); option.value = group; category.append(option);
  }
  const searchField = node("div"); searchField.append(searchLabel, search);
  const categoryField = node("div"); categoryField.append(categoryLabel, category);
  filters.append(searchField, categoryField);
  const count = node("p", "challenge-help"); count.id = "exercise-icon-count"; count.setAttribute("aria-live", "polite");
  const artworkNotice = node("p", "challenge-help"); artworkNotice.hidden = true; artworkNotice.setAttribute("role", "status");
  ensureIconSprite().then(loaded => {
    if (!loaded) { artworkNotice.textContent = "Icon previews couldn’t load. You can still choose an exercise by name."; artworkNotice.hidden = false; }
  });
  const choices = node("div"); choices.className = "exercise-icon-sections";
  const renderChoices = () => {
    choices.replaceChildren();
    const matches = exerciseIcons.filter(icon => (!category.value || icon.group === category.value) && matchesExerciseIcon(icon, search.value));
    count.textContent = `${matches.length} exercise icons`;
    for (const group of exerciseIconGroups) {
      const entries = matches.filter(icon => icon.group === group); if (!entries.length) continue;
      const grid = node("div", "exercise-icon-grid"); grid.setAttribute("aria-label", group);
      choices.append(node("h4", "exercise-icon-group", group), grid);
      for (const icon of entries) {
        const button = node("button", "exercise-icon-choice"); button.type = "button";
        button.dataset.icon = icon.id; button.setAttribute("aria-pressed", String(input.value === icon.id));
        button.append(iconImage(icon.id), node("span", "", icon.title));
        button.addEventListener("click", () => {
          input.value = icon.id; input.dispatchEvent(new Event("input", { bubbles: true }));
        });
        grid.append(button);
      }
    }
    if (!matches.length) {
      choices.append(node("p", "challenge-help", "No matching icons. Try another name or category."));
      const clear = node("button", "secondary", "Clear icon filters"); clear.type = "button";
      clear.addEventListener("click", () => { search.value = ""; category.value = ""; renderChoices(); search.focus(); });
      choices.append(clear);
    }
  };
  const update = () => {
    preview.replaceChildren();
    const image = iconImage(input.value, 44); if (image) preview.append(image);
    preview.append(node("span", "", iconTitle(input.value)));
    for (const button of choices.querySelectorAll("button[data-icon]")) button.setAttribute("aria-pressed", String(button.dataset.icon === input.value));
  };
  // Browsing is not a draft edit and must not trigger schedule validation.
  search.addEventListener("input", event => { event.stopPropagation(); renderChoices(); });
  search.addEventListener("keydown", event => { if (event.key === "Enter") event.preventDefault(); });
  category.addEventListener("input", event => { event.stopPropagation(); renderChoices(); });
  input.addEventListener("input", update); update(); renderChoices();
  details.append(filters, artworkNotice, count, choices); field.append(preview, details);
}

export function createChallengeWorkspace({ api, notice }) {
  let state, selected, draft, busy = false, generation = 0, dirty = false, currentForm;
  function resetDraft(item) { selected = item?.id; draft = structuredClone(item?.draft ?? initialInput()); draft.stepSeconds ??= 1; dirty = false; }
  function setBusy(value) {
    busy = value;
    $("challenge-refresh").disabled = value;
    $("challenge-new").disabled = value || !state;
    $("challenge-list").setAttribute("aria-busy", String(value));
    currentForm?.querySelectorAll("input, select, textarea, button").forEach(el => { el.disabled = value; });
  }
  function discardConfirmed() { return !dirty || confirm("Discard your unsaved challenge changes?"); }
  function rowStatus(item) {
    if (!item.published) return "Draft";
    const generated = buildChallenge(item.id, item.publicationRevision, item.draft);
    return JSON.stringify(generated) === JSON.stringify(item.published) ? "Published" : "Unpublished changes";
  }
  function renderList() {
    $("challenge-list").replaceChildren(...(state?.items ?? []).map(item => {
      const row = node("button", "request-row"); row.type = "button"; row.setAttribute("aria-pressed", String(selected === item.id));
      const top = node("div", "row-top");
      const image = iconImage(item.draft.icon, 28); if (image) top.append(image);
      top.append(node("span", "row-title", item.draft.name),
        node("span", `badge ${item.published ? "badge-implemented" : "badge-planned"}`, rowStatus(item)));
      row.append(top, node("p", "row-excerpt", `${item.draft.days} days · ${duration(item.draft.startSeconds)} → ${duration(item.draft.maximumSeconds)}`));
      row.addEventListener("click", () => { if (busy || !discardConfirmed()) return; resetDraft(item); notice(""); render(); });
      return row;
    }));
    if (state && !state.items.length) $("challenge-list").append(node("p", "empty", "Create your first challenge to get started."));
    $("challenge-count").textContent = state ? `${state.items.filter(i => i.published).length} published · ${state.items.length} total` : "Not loaded";
  }
  function readForm() {
    const form = currentForm;
    const result = {};
    for (const key of Object.keys(labels)) {
      const value = form.elements.namedItem(key).value;
      result[key] = ["days", "startSeconds", "maximumSeconds", "stepSeconds", "plateauDays"].includes(key) ? Number(value) :
        key === "badgeDays" ? (value.trim() ? value.split(",").map(v => Number(v.trim())) : []) : value;
    }
    return result;
  }
  function renderPreview() {
    const target = $("challenge-schedule"), summary = $("challenge-preview-summary");
    target.replaceChildren();
    try {
      const input = parseChallengeInput(readForm());
      const plan = buildChallenge(selected ?? "preview", 1, input);
      summary.textContent = `${input.days} days, from ${duration(input.startSeconds)} to ${duration(input.maximumSeconds)}. ${duration(input.stepSeconds)} steps spread across the build-up. Days ${input.days - input.plateauDays + 1}–${input.days} stay at the maximum.`;
      for (const [index, seconds] of plan.daySeconds.entries()) {
        const day = index + 1, badge = input.badgeDays.includes(day);
        const cell = node("li", `challenge-day${seconds === input.maximumSeconds ? " at-maximum" : ""}${badge ? " milestone" : ""}`);
        cell.append(node("span", "", `Day ${day}`), node("strong", "", duration(seconds)));
        if (badge) cell.append(node("small", "", "★ Badge"));
        target.append(cell);
      }
      $("challenge-validation").hidden = true;
      return input;
    } catch (error) {
      summary.textContent = "Complete the fields to preview the exact daily targets.";
      $("challenge-validation").textContent = error.message;
      $("challenge-validation").hidden = !dirty;
      return undefined;
    }
  }
  function renderEditor() {
    const editor = $("challenge-editor"); editor.replaceChildren(); currentForm = undefined;
    if (!draft) { editor.append(node("p", "empty", "Select a challenge or create a new one. Refresh if challenges haven’t loaded.")); return; }
    const item = state?.items.find(i => i.id === selected);
    editor.append(node("span", "eyebrow", item?.published ? "MAKE ROOM FOR THE NEXT HABIT" : "A LITTLE, EVERY DAY"), node("h2", "", item ? item.draft.name : "Create a challenge"),
      node("p", "challenge-help", "Save a draft while you work. Publish when you’re ready for it to appear in the app. Joined challenges keep their original schedule."));
    const form = node("form", "challenge-form"); form.autocomplete = "off"; currentForm = form;
    for (const [key, labelText] of Object.entries(labels)) {
      const field = node("div", `challenge-field${["name", "summary", "badgeDays", "icon"].includes(key) ? " full-width" : ""}`);
      const label = node("label", "", labelText); label.htmlFor = `challenge-${key}`;
      const input = node(key === "icon" ? "select" : key === "summary" ? "textarea" : "input");
      input.id = `challenge-${key}`; input.name = key;
      if (key === "icon") {
        for (const group of exerciseIconGroups) {
          const section = node("optgroup"); section.label = group;
          for (const icon of icons.filter(id => (exerciseIcons.find(icon => icon.id === id)?.group ?? "Activities") === group)) {
            const option = node("option", "", iconTitle(icon)); option.value = icon; section.append(option);
          }
          input.append(section);
        }
      }
      else if (["days", "startSeconds", "maximumSeconds", "stepSeconds", "plateauDays"].includes(key)) {
        input.type = "number"; input.min = key === "days" ? "2" : "1"; input.max = key.includes("Seconds") ? "3599" : "366"; input.step = "1";
      } else if (key === "summary") { input.rows = 3; input.maxLength = 1000; }
      else { input.type = "text"; if (key !== "badgeDays") input.maxLength = 120; }
      input.value = key === "badgeDays" ? draft[key].join(", ") : String(draft[key]);
      input.required = key !== "badgeDays";
      field.append(label, input);
      if (key === "icon") addIconChoices(field, input);
      if (key === "badgeDays") field.append(node("small", "challenge-help", "Comma-separated calendar days, such as 1, 10, 20, 30. Missing earlier days won’t prevent a milestone badge."));
      if (key === "stepSeconds") field.append(node("small", "challenge-help", "Targets repeat to keep the maximum for the final days. Short plans may skip steps; the last step is capped at the maximum."));
      if (key === "summary") field.append(node("small", "challenge-help", "Shown in the app. Use one paragraph without line breaks."));
      form.append(field);
    }
    const validation = node("p", "notice full-width"); validation.id = "challenge-validation"; validation.hidden = true; validation.setAttribute("role", "status");
    form.append(validation);
    const preview = node("section", "challenge-preview full-width"); preview.setAttribute("aria-label", "Schedule preview");
    const summary = node("p", "challenge-help"); summary.id = "challenge-preview-summary"; summary.setAttribute("aria-live", "polite");
    const grid = node("ol", "challenge-schedule"); grid.id = "challenge-schedule";
    preview.append(node("h3", "", "Your daily targets"), summary, grid); form.append(preview);
    const actions = node("div", "challenge-actions full-width");
    const save = node("button", "secondary", "Save draft"); save.type = "submit";
    const publish = node("button", "primary", item?.published ? "Publish changes" : "Publish challenge"); publish.type = "button";
    publish.addEventListener("click", () => submit("publish")); actions.append(save, publish);
    if (item?.published) { const unpublish = node("button", "text-button", "Unpublish"); unpublish.type = "button"; unpublish.addEventListener("click", () => submit("unpublish")); actions.append(unpublish); }
    form.append(actions);
    form.addEventListener("input", () => { dirty = true; draft = readForm(); renderPreview(); });
    form.addEventListener("submit", event => { event.preventDefault(); submit("save"); });
    editor.append(form); renderPreview();
  }
  function render() { renderList(); renderEditor(); setBusy(busy); }
  async function load() {
    if (busy || !discardConfirmed()) return;
    const current = generation; setBusy(true); notice("");
    try {
      const next = await api("/admin/challenges");
      if (current !== generation) return;
      state = next; resetDraft(state.items.find(i => i.id === selected) ?? state.items[0]); render();
    } catch (error) { if (current === generation) notice(error.message); }
    finally { if (current === generation) setBusy(false); }
  }
  async function submit(action) {
    if (busy || !state) return;
    let input;
    if (action !== "unpublish") {
      dirty = true; input = renderPreview();
      if (!input || !currentForm.reportValidity()) return;
    }
    if (action === "publish" && !confirm("Publish this schedule to the CueFit app? Existing enrollments keep their saved plan.")) return;
    if (action === "unpublish" && !confirm("Hide this challenge from Explore? Joined challenges and badges are preserved. Unsaved edits will be discarded.")) return;
    const id = selected ?? `challenge-${crypto.randomUUID()}`;
    const current = generation; setBusy(true); notice("");
    try {
      const next = await api(`/admin/challenges/${encodeURIComponent(id)}`, { method: "PUT", body: JSON.stringify({ revision: state.revision, action, ...(input ? { challenge: input } : {}) }) });
      if (current !== generation) return;
      state = next; resetDraft(state.items.find(i => i.id === id)); render();
      notice(action === "publish" ? "Published. Users see the challenge when they refresh Explore. Cached catalogs may take up to five minutes to update." :
        action === "unpublish" ? "Unpublished. Existing enrollments and badges are unchanged." : "Draft saved. The app catalog is unchanged.", true);
    } catch (error) { if (current === generation) notice(error.message); }
    finally { if (current === generation) setBusy(false); }
  }
  $("challenge-refresh").addEventListener("click", load);
  $("challenge-new").addEventListener("click", () => { if (busy || !state || !discardConfirmed()) return; resetDraft(); notice(""); render(); $("challenge-name").focus(); });
  window.addEventListener("beforeunload", event => { if (dirty) { event.preventDefault(); event.returnValue = ""; } });
  return {
    async show() { $("challenges-workspace").hidden = false; if (!state) await load(); },
    hide() { $("challenges-workspace").hidden = true; },
    clear() {
      generation++; state = undefined; selected = undefined; draft = undefined; currentForm = undefined; dirty = false; busy = false;
      $("challenges-workspace").hidden = true;
      $("challenge-list").replaceChildren(); $("challenge-editor").replaceChildren(); $("challenge-count").textContent = "";
    },
  };
}
