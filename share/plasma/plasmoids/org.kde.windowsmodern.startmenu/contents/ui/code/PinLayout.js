// SPDX-License-Identifier: GPL-3.0-or-later
// Only stable Kicker IDs are stored. A stale layout must never resurrect an unpinned app.
function reconcile(json, ids) {
    let saved
    try { saved = JSON.parse(json) } catch (_) {}
    const remaining = new Set(ids)
    const groups = new Set()
    const out = []
    for (const e of Array.isArray(saved) ? saved : []) {
        if (!e || typeof e.key !== "string") continue
        if (Array.isArray(e.apps)) {
            if (!e.key.startsWith("group:") || groups.has(e.key)) continue
            groups.add(e.key)
            const keys = e.apps.filter(k => remaining.delete(k))
            if (keys.length > 1) out.push({key:e.key, name:String(e.name || "文件夹"), apps:keys})
            else if (keys.length) out.push({key:keys[0]})
        } else if (remaining.delete(e.key)) out.push({key:e.key})
    }
    for (const key of ids) if (remaining.delete(key)) out.push({key:key})
    return out
}

function change(entries, key, op, target, value) {
    const out = JSON.parse(JSON.stringify(entries))
    const find = k => out.findIndex(e => e.key === k)
    const pos = find(key)
    const owner = out.find(e => e.apps && e.apps.includes(key))
    if (pos < 0 && !owner) return entries
    if (op === "rename" || op === "dissolve") {
        if (pos < 0 || !out[pos].apps) return entries
        if (op === "rename") out[pos].name = value.trim() || "文件夹"
        else out.splice(pos, 1, ...out[pos].apps.map(k => ({key:k})))
        return out
    }
    if (key === target) return entries
    if (op === "inside") {
        if (!owner || !owner.apps.includes(target)) return entries
        owner.apps.splice(owner.apps.indexOf(key), 1)
        owner.apps.splice(owner.apps.indexOf(target) + (value ? 1 : 0), 0, key)
        return out
    }
    const item = owner ? {key:key} : out[pos]
    if (owner) {
        if (op === "merge" && target === owner.key) return entries
        owner.apps.splice(owner.apps.indexOf(key), 1)
    } else out.splice(pos, 1)
    const dest = find(target)
    if (target && dest < 0) return entries
    if (op === "merge") {
        if (item.apps || dest < 0) return entries
        if (out[dest].apps) out[dest].apps.push(key)
        else out[dest] = {key:"group:" + Date.now() + "-" + Math.floor(Math.random()*100000),
                          name:"文件夹", apps:[target, key]}
    } else if (op === "before" || op === "after") {
        out.splice(dest < 0 ? out.length : dest + (op === "after" ? 1 : 0), 0, item)
    } else return entries
    if (owner && owner.apps.length === 1) out[find(owner.key)] = {key:owner.apps[0]}
    return out
}
