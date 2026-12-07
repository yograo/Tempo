const $ = id => document.getElementById(id);
const node = (tag, text, className) => { const el = document.createElement(tag); if (text !== undefined) el.textContent = text; if (className) el.className = className; return el; };
// Scan pages can overlap. Replace versions instead of adding their counters twice.
export function mergeReports(previous, page) {
  const rows = new Map(previous.map(row => [row.challengeVersion, row]));
  for (const row of page) rows.set(row.challengeVersion, row);
  return [...rows.values()].sort((a, b) => a.challengeId.localeCompare(b.challengeId) || b.challengeRevision - a.challengeRevision);
}
export function reportTotals(rows) {
  return rows.reduce((totals, row) => ({ joins: totals.joins + row.joins,
    milestones: totals.milestones + Object.values(row.milestones).reduce((sum, n) => sum + n, 0) }), { joins: 0, milestones: 0 });
}
export function createReportWorkspace({ api, notice, catalogEnabled = () => false }) {
  let rows = [], names = new Map(), cursor, busy = false, loaded = false, generation = 0;
  function render() {
    const totals = reportTotals(rows);
    $("report-summary").textContent = `${totals.joins.toLocaleString()} enrollments · ${totals.milestones.toLocaleString()} milestones earned`;
    $("report-scope").textContent = `${rows.length} challenge versions loaded. ${cursor ? "More versions are available; totals cover loaded versions only." : "All available versions loaded."} All-time counts; refresh for recent uploads. Pages are not a point-in-time snapshot.`;
    $("report-more").hidden = !cursor;
    const body = $("report-rows"); body.replaceChildren();
    for (const row of rows) {
      const tr = node("tr"); const title = node("th"); title.scope = "row";
      title.append(node("strong", names.get(row.challengeId) ?? row.challengeId), node("span", `${row.challengeId} · Version ${row.challengeRevision}`, "report-version")); tr.append(title);
      tr.append(node("td", row.joins.toLocaleString()));
      for (const day of [1, 10, 20, 30]) tr.append(node("td", (row.milestones[day] ?? 0).toLocaleString()));
      const others = Object.entries(row.milestones).filter(([day]) => ![1, 10, 20, 30].includes(Number(day))).sort(([a], [b]) => Number(a) - Number(b));
      tr.append(node("td", others.length ? others.map(([day, count]) => `Day ${day}: ${count.toLocaleString()}`).join(" · ") : "—")); body.append(tr);
    }
    $("report-empty").hidden = rows.length > 0;
  }
  async function load(reset = false) {
    if (busy) return;
    busy = true; const current = generation;
    $("report-refresh").disabled = true; $("report-more").disabled = true; notice("");
    try {
      const [page, catalog] = await Promise.all([
        api(`/admin/challenge-reports${!reset && cursor ? `?cursor=${encodeURIComponent(cursor)}` : ""}`),
        catalogEnabled() ? api("/admin/challenges").catch(() => undefined) : Promise.resolve(undefined),
      ]);
      if (current !== generation) return;
      if (catalog) names = new Map(catalog.items.map(item => [item.id, item.draft.name]));
      rows = mergeReports(reset ? [] : rows, page.items); cursor = page.nextCursor; loaded = true; render();
    } catch (error) { if (current === generation) notice(error.message || "Could not load reports. Try refreshing."); }
    finally { if (current === generation) { busy = false; $("report-refresh").disabled = false; $("report-more").disabled = false; } }
  }
  $("report-refresh").addEventListener("click", () => load(true));
  $("report-more").addEventListener("click", () => load());
  return {
    async show() { $("reports-workspace").hidden = false; if (!loaded) await load(true); },
    hide() { $("reports-workspace").hidden = true; },
    clear() {
      generation++; rows = []; names = new Map(); cursor = undefined; busy = false; loaded = false;
      $("reports-workspace").hidden = true; $("report-rows").replaceChildren();
      $("report-summary").textContent = ""; $("report-scope").textContent = "";
      $("report-more").hidden = true; $("report-refresh").disabled = false;
    },
  };
}
