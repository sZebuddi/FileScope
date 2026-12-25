// FileScope.js - additions to the page made by ZC Studio Designer. Author: ZebnClaude
// Run once by FileScope_App.pbi when the page is there, so FileScope.html can be
// generated again without losing anything.
if (!window.fsTable) {
	document.head.insertAdjacentHTML("beforeend", `<style>
		.tbl td { max-width: 300px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
		.tbl th { cursor: pointer; white-space: nowrap; user-select: none; }
		.tbl .r { text-align: right; font-variant-numeric: tabular-nums; }
		.tbl th.up::after { content: " \\25B2"; font-size: 9px; } .tbl th.down::after { content: " \\25BC"; font-size: 9px; }
		.tbl tr.dup td:last-child { color: #f5b94c; } .tbl tr.diff td:last-child { color: #3ccf91; }
		.tbl tr.link td:last-child { color: #4fa3ff; } .tbl tr.bad td:last-child { color: #ef6461; }
		.tbl tr.wait td:last-child { color: var(--muted); }
		#tblGroups td:first-child, #tblFiles td:nth-child(2) { width: 100%; max-width: 0; }
		#tblFiles td:nth-child(2) { direction: rtl; text-align: left; }
		#tblGroups td, #tblFiles td, #tblGroups th, #tblFiles th { padding-left: 9px; padding-right: 9px; }
		button.b { white-space: nowrap; }
		.bch .bn, .bch .bl { flex: none; }
		button.b:disabled { opacity: .45; cursor: default; border-color: var(--line); transform: none; }
	</style>`);

	// rows: [key, class, cell, cell ...]; align: one letter for each column, l or r
	window.fsTable = (id, rows, align, col, down, sel) => {
		const t = document.getElementById(id), box = t.parentElement, top = box.scrollTop, body = document.createDocumentFragment();
		[...t.tHead.rows[0].cells].forEach((h, i) => h.className = (align[i] === "r" ? "r " : "") + (i === col ? (down ? "down" : "up") : ""));
		for (const [key, cls, ...cells] of rows) {
			const tr = document.createElement("tr");
			tr.dataset.k = key; tr.className = cls + (String(key) === String(sel) ? " sel" : "");
			cells.forEach((v, i) => {
				const td = tr.insertCell(), s = document.createElement("bdi");
				s.textContent = v; td.append(s); td.title = v; if (align[i] === "r") td.className = "r";
			});
			body.append(tr);
		}
		t.tBodies[0].replaceChildren(body);
		box.scrollTop = top;
	};
	window.fsTop = id => { document.getElementById(id).parentElement.scrollTop = 0; };
	window.fsButton = (id, text, on) => { const b = document.getElementById(id); b.textContent = text; b.disabled = !on; };
	// the whole chart at once: "name|value,name|value"
	window.fsChart = (id, title, data) => {
		const e = document.getElementById(id), d = data.split(",").filter(s => s), last = d.pop();
		e.dataset.t = title; e.dataset.d = d.join(",");
		if (last) zcDo(id, "set", last); else zcDo(id, "clear", "");
	};
	for (const id of ["tblTypes", "tblGroups", "tblFiles"]) {
		const t = document.getElementById(id);
		t.tHead.addEventListener("click", e => { const h = e.target.closest("th"); if (h) send(id, "sort", h.cellIndex); });
		t.tBodies[0].addEventListener("click", e => { const r = e.target.closest("tr"); if (r) send(id, "key", r.dataset.k); });
		t.tBodies[0].addEventListener("dblclick", e => { const r = e.target.closest("tr"); if (r) send(id, "open", r.dataset.k); });
	}
	let wait = 0;
	document.getElementById("txtFind").addEventListener("input", e => { clearTimeout(wait); wait = setTimeout(() => send("txtFind", "type", e.target.value), 200); });
}
send("app", "ready", "");
