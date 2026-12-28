import { parseRoutineInput, moveStep, icons, exerciseIcons, exerciseIconGroups, MAX_STEPS } from "/routine-model.js";
const $ = id => document.getElementById(id);
const node = (tag, className, text) => {
  const el = document.createElement(tag);
  if (className) el.className = className;
  if (text !== undefined) el.textContent = text;
  return el;
};
const iconTitle = id => exerciseIcons.find(icon => icon.id === id)?.title ?? (id === "jumpRope" ? "Jump rope" : id[0].toUpperCase() + id.slice(1));
const duration = seconds => seconds >= 60 ? `${Math.floor(seconds / 60)}m${seconds % 60 ? ` ${seconds % 60}s` : ""}` : `${seconds}s`;
// Controls whose state depends on the step list keep it while the whole form is busy.
const lock = (el, disabled) => { el.disabled = disabled; el.dataset.locked = disabled ? "1" : ""; return el; };
const newStep = kind => kind === "rest" ? { kind, name: "Rest", seconds: 15 } : { kind, name: "", seconds: 40, icon: "strength" };
const initialInput = () => ({ name: "", summary: "", icon: "intervals", steps: [newStep("exercise"), newStep("rest"), newStep("exercise")] });

function iconSelect(id, value) {
  const select = node("select"); select.id = id;
  for (const group of exerciseIconGroups) {
    const section = node("optgroup"); section.label = group;
    for (const icon of icons.filter(icon => (exerciseIcons.find(e => e.id === icon)?.group ?? "Activities") === group)) {
      const option = node("option", "", iconTitle(icon)); option.value = icon; section.append(option);
    }
    select.append(section);
  }
  select.value = value; return select;
}

export function createRoutineWorkspace({ api, notice }) {
  let state, selected, draft, busy = false, generation = 0, dirty = false, currentForm;
  const resetDraft = item => { selected = item?.id; draft = structuredClone(item?.draft ?? initialInput()); dirty = false; };
  function setBusy(value) {
    busy = value;
    $("routine-refresh").disabled = value; $("routine-new").disabled = value || !state;
    $("routine-list").setAttribute("aria-busy", String(value));
    currentForm?.querySelectorAll("input, select, textarea, button").forEach(el => { el.disabled = value || el.dataset.locked === "1"; });
  }
  const discardConfirmed = () => !dirty || confirm("Discard your unsaved routine changes?");
  function rowStatus(item) {
    if (!item.published) return "Draft";
    const { id, revision, ...published } = item.published;
    return JSON.stringify(published) === JSON.stringify(parseRoutineInput(item.draft)) ? "Published" : "Unpublished changes";
  }
  const total = steps => steps.reduce((sum, step) => sum + (Number.isInteger(step.seconds) ? step.seconds : 0), 0);
  function renderList() {
    $("routine-list").replaceChildren(...(state?.items ?? []).map(item => {
      const row = node("button", "request-row"); row.type = "button"; row.setAttribute("aria-pressed", String(selected === item.id));
      const top = node("div", "row-top");
      top.append(node("span", "row-title", item.draft.name), node("span", `badge ${item.published ? "badge-implemented" : "badge-planned"}`, rowStatus(item)));
      row.append(top, node("p", "row-excerpt", `${item.draft.steps.filter(s => s.kind === "exercise").length} exercises · ${duration(total(item.draft.steps))}`));
      row.addEventListener("click", () => { if (busy || !discardConfirmed()) return; resetDraft(item); notice(""); render(); });
      return row;
    }));
    if (state && !state.items.length) $("routine-list").append(node("p", "empty", "Create your first routine to get started."));
    $("routine-count").textContent = state ? `${state.items.filter(i => i.published).length} published · ${state.items.length} total` : "Not loaded";
  }
  function readForm() {
    const f = currentForm.elements;
    const steps = [...currentForm.querySelectorAll(".routine-step")].map(row => {
      const kind = row.dataset.kind, step = { kind, name: row.querySelector("[data-field=name]").value, seconds: Number(row.querySelector("[data-field=seconds]").value) };
      if (kind === "exercise") step.icon = row.querySelector("[data-field=icon]").value;
      return step;
    });
    return { name: f.namedItem("name").value, summary: f.namedItem("summary").value, icon: f.namedItem("icon").value, steps };
  }
  function renderPreview() {
    const summary = $("routine-preview-summary"), list = $("routine-preview-steps");
    list.replaceChildren();
    try {
      const input = parseRoutineInput(readForm());
      summary.textContent = `${input.steps.filter(s => s.kind === "exercise").length} exercises · ${duration(total(input.steps))} in total. Six seconds of preparation are added by the app.`;
      for (const [index, step] of input.steps.entries()) {
        const cell = node("li", `challenge-day${step.kind === "rest" ? "" : " at-maximum"}`);
        cell.append(node("span", "", `${index + 1}. ${step.kind === "rest" ? "Rest" : iconTitle(step.icon)}`), node("strong", "", duration(step.seconds)), node("small", "", step.name || (step.kind === "rest" ? "Rest" : "")));
        list.append(cell);
      }
      $("routine-validation").hidden = true;
      return input;
    } catch (error) {
      summary.textContent = "Complete the fields to preview the routine.";
      $("routine-validation").textContent = error.message; $("routine-validation").hidden = !dirty;
      return undefined;
    }
  }
  function field(labelText, control, full = true) {
    const wrapper = node("div", `challenge-field${full ? " full-width" : ""}`);
    const label = node("label", "", labelText); label.htmlFor = control.id; wrapper.append(label, control); return wrapper;
  }
  function stepRow(step, index, count) {
    const row = node("li", "routine-step"); row.dataset.kind = step.kind;
    const n = `routine-step-${index}`;
    const name = node("input"); name.id = `${n}-name`; name.type = "text"; name.maxLength = 60; name.value = step.name; name.dataset.field = "name"; name.required = step.kind === "exercise";
    const seconds = node("input"); seconds.id = `${n}-seconds`; seconds.type = "number"; seconds.min = "1"; seconds.max = "3599"; seconds.step = "1"; seconds.value = String(step.seconds); seconds.dataset.field = "seconds"; seconds.required = true;
    const title = node("strong", "", `${index + 1}. ${step.kind === "rest" ? "Rest" : "Exercise"}`);
    const controls = node("div", "routine-step-controls");
    const button = (text, label, action, disabled) => {
      const b = node("button", "secondary", text); b.type = "button"; b.setAttribute("aria-label", `${label} step ${index + 1}`); lock(b, disabled);
      b.addEventListener("click", () => { draft = readForm(); action(); dirty = true; renderEditor(); setBusy(busy); }); return b;
    };
    controls.append(
      button("↑", "Move up", () => { draft.steps = moveStep(draft.steps, index, -1); }, index === 0),
      button("↓", "Move down", () => { draft.steps = moveStep(draft.steps, index, 1); }, index === count - 1),
      button("Remove", "Remove", () => { draft.steps.splice(index, 1); }, count === 1));
    row.append(title, controls, field("Name", name, false), field("Seconds", seconds, false));
    if (step.kind === "exercise") { const icon = iconSelect(`${n}-icon`, step.icon); icon.dataset.field = "icon"; row.append(field("Icon", icon, false)); }
    return row;
  }
  function renderEditor() {
    const editor = $("routine-editor"); editor.replaceChildren(); currentForm = undefined;
    if (!draft) { editor.append(node("p", "empty", "Select a routine or create a new one. Refresh if routines haven’t loaded.")); return; }
    const item = state?.items.find(i => i.id === selected);
    editor.append(node("span", "eyebrow", "READY WHEN YOU ARE"), node("h2", "", item ? item.draft.name : "Create a routine"),
      node("p", "challenge-help", "Save a draft while you work. Publish when you’re ready for it to appear in the app’s routine catalog. Routines people have already added keep their own copy."));
    const form = node("form", "challenge-form"); form.autocomplete = "off"; currentForm = form;
    const name = node("input"); name.id = "routine-name"; name.name = "name"; name.type = "text"; name.maxLength = 80; name.required = true; name.value = draft.name;
    const summary = node("textarea"); summary.id = "routine-summary"; summary.name = "summary"; summary.rows = 3; summary.maxLength = 500; summary.value = draft.summary;
    const icon = iconSelect("routine-icon", draft.icon); icon.name = "icon";
    form.append(field("Routine name", name), field("Short description", summary), field("Routine icon", icon));
    const steps = node("ol", "routine-steps full-width"); steps.setAttribute("aria-label", "Routine steps");
    draft.steps.forEach((step, index) => steps.append(stepRow(step, index, draft.steps.length)));
    form.append(steps);
    const add = node("div", "challenge-actions full-width");
    for (const kind of ["exercise", "rest"]) {
      const b = node("button", "secondary", `+ Add ${kind}`); b.type = "button"; lock(b, draft.steps.length >= MAX_STEPS);
      b.addEventListener("click", () => { draft = readForm(); draft.steps.push(newStep(kind)); dirty = true; renderEditor(); setBusy(busy); }); add.append(b);
    }
    form.append(add);
    const validation = node("p", "notice full-width"); validation.id = "routine-validation"; validation.hidden = true; validation.setAttribute("role", "status");
    form.append(validation);
    const preview = node("section", "challenge-preview full-width"); preview.setAttribute("aria-label", "Routine preview");
    const previewSummary = node("p", "challenge-help"); previewSummary.id = "routine-preview-summary"; previewSummary.setAttribute("aria-live", "polite");
    const grid = node("ol", "challenge-schedule"); grid.id = "routine-preview-steps";
    preview.append(node("h3", "", "Your routine"), previewSummary, grid); form.append(preview);
    const actions = node("div", "challenge-actions full-width");
    const save = node("button", "secondary", "Save draft"); save.type = "submit";
    const publish = node("button", "primary", item?.published ? "Publish changes" : "Publish routine"); publish.type = "button";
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
      const next = await api("/admin/routines");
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
    if (action === "publish" && !confirm("Publish this routine to the CueFit app? People who already added it keep their own copy.")) return;
    if (action === "unpublish" && !confirm("Hide this routine from the app catalog? Routines people already added are unchanged. Unsaved edits will be discarded.")) return;
    const id = selected ?? `routine-${crypto.randomUUID()}`;
    const current = generation; setBusy(true); notice("");
    try {
      const next = await api(`/admin/routines/${encodeURIComponent(id)}`, { method: "PUT", body: JSON.stringify({ revision: state.revision, action, ...(input ? { routine: input } : {}) }) });
      if (current !== generation) return;
      state = next; resetDraft(state.items.find(i => i.id === id)); render();
      notice(action === "publish" ? "Published. People see the routine when they refresh the catalog. Cached catalogs may take up to five minutes to update." :
        action === "unpublish" ? "Unpublished. Routines people already added are unchanged." : "Draft saved. The app catalog is unchanged.", true);
    } catch (error) { if (current === generation) notice(error.message); }
    finally { if (current === generation) setBusy(false); }
  }
  $("routine-refresh").addEventListener("click", load);
  $("routine-new").addEventListener("click", () => { if (busy || !state || !discardConfirmed()) return; resetDraft(); notice(""); render(); $("routine-name").focus(); });
  window.addEventListener("beforeunload", event => { if (dirty) { event.preventDefault(); event.returnValue = ""; } });
  return {
    async show() { $("routines-workspace").hidden = false; if (!state) await load(); },
    hide() { $("routines-workspace").hidden = true; },
    clear() {
      generation++; state = undefined; selected = undefined; draft = undefined; currentForm = undefined; dirty = false; busy = false;
      $("routines-workspace").hidden = true;
      $("routine-list").replaceChildren(); $("routine-editor").replaceChildren(); $("routine-count").textContent = "";
    },
  };
}
