// Faith Circle — shared helpers for app.html and admin.html
(function(){
  const cfg = window.FC_CONFIG || {};
  const ready = /^https:\/\//.test(cfg.SUPABASE_URL || "") && (cfg.SUPABASE_ANON_KEY || "").length > 20;
  const sb = ready ? supabase.createClient(cfg.SUPABASE_URL, cfg.SUPABASE_ANON_KEY) : null;
  const $ = (s, r=document) => r.querySelector(s);
  const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
  const stars = n => "★".repeat(n) + "☆".repeat(5 - n);
  const avg = r => r && r.length ? (r.reduce((a,b)=>a+b.rating,0)/r.length).toFixed(1) : null;
  const when = d => new Date(d).toLocaleDateString(undefined,{month:"short",day:"numeric",year:"numeric"});
  const TRADES = ["Roofing","Plumbing","Electrical","HVAC","Painting","Landscaping","Carpentry","Flooring","Cleaning","Auto repair","Handyman","Other"];
  const logo = `<svg viewBox="0 0 64 64" aria-hidden="true"><circle cx="32" cy="32" r="26" fill="none" stroke="#C8923A" stroke-width="4.5" stroke-linecap="round" stroke-dasharray="11.6 4.73"/><path d="M32 11v9M28 14.5h8" stroke="currentColor" stroke-width="3" stroke-linecap="round"/><path d="M17 37 32 23l15 14" fill="none" stroke="currentColor" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/><path d="M21.5 34.5V46h21V34.5" fill="none" stroke="currentColor" stroke-width="4" stroke-linejoin="round"/><rect x="28.5" y="37" width="7" height="9" rx="1.5" fill="#C8923A"/></svg>`;
  const notConnected = `<main class="setup card"><h1>Almost there</h1><p>This copy of Faith Circle isn't connected to its database yet.</p><p class="hint">Open <code>assets/config.js</code>, paste your Supabase Project URL and anon key, then redeploy. SETUP.md walks through it.</p></main>`;
  // Friendlier database error text
  const nice = e => {
    const m = (e && (e.message || e.error_description)) || String(e || "Something went wrong");
    if (/row-level security/i.test(m)) return "You don't have permission to do that yet.";
    if (/duplicate key.*reviews/i.test(m)) return "You've already reviewed this business.";
    if (/Invalid login/i.test(m)) return "That email and password don't match.";
    return m;
  };
  window.FC = { sb, ready, $, esc, stars, avg, when, TRADES, logo, notConnected, nice };
  if ("serviceWorker" in navigator && location.protocol === "https:") navigator.serviceWorker.register("/sw.js").catch(()=>{});
})();
