'use strict';
// Portada de la web (rediseño 2026-11): buscador y atajos arriba, destacado
// compacto, filas horizontales por categoría y el catálogo completo debajo.
// La app Android (yomaNative) conserva su portada propia de catalog.js.
const HOME_CATEGORIES = [['TV Anime','Series'],['Película','Películas'],['OVA','OVA'],['ONA','ONA'],['Especial','Especiales']];
const HOME_GENRES = ['Acción','Comedia','Romance','Fantasía','Isekai','Shounen','Recuentos de la Vida','Misterio','Deportes','Terror','Ciencia Ficción','Seinen'];
let homeHeroIndex = 0, homeHeroTimer = null, homeHeroPaused = false;
let homeUpdated = null, homeUpdatedBusy = false, homeUpdatedUser = -1, homeUpdatedSequence = 0;
function homeActive() {
  return typeof yomaNative !== 'function' || !yomaNative();
}
function homeToday() {
  return (new Date().getDay() + 6) % 7 + 1;
}
function homeFiltered() {
  const f = catalogFilters;
  return Object.keys(f).some(k => k !== 'page' && (Array.isArray(f[k]) ? f[k].length : String(f[k]) !== String(CATALOG_DEFAULTS[k]))) || f.page > 1;
}
function homeAdvancedCount() {
  return Object.keys(catalogFilters).filter(k => !['page','search','category','order'].includes(k))
    .reduce((n,k) => n + (Array.isArray(catalogFilters[k]) ? catalogFilters[k].length : Number(catalogFilters[k] !== CATALOG_DEFAULTS[k])), 0);
}
function homeFeatured() {
  const rows = state.anime.filter(a => a.active && a.cover);
  rows.sort((a,b) => (Number(b.updated_at)||0) - (Number(a.updated_at)||0));
  const picked = rows.filter(a => a.synopsis).slice(0, 6);
  return picked.length ? picked : (catalogState?.items || []).slice(0, 6);
}
function homeChip(label, key, value, pressed) {
  return `<button class="discover-chip ${pressed ? 'selected' : ''}" data-home-chip="${e(key)}" data-value="${e(value)}" aria-pressed="${pressed}">${e(label)}</button>`;
}
function homeDiscoverBar() {
  const f = catalogFilters, advanced = homeAdvancedCount(), categories = catalogState?.categories || HOME_CATEGORIES.map(([c]) => c);
  const genres = catalogState?.genres ? HOME_GENRES.filter(g => catalogState.genres.includes(g)) : HOME_GENRES;
  const orders = Object.entries(CATALOG_ORDERS).filter(([k]) => k !== 'score' || state.user || f.order === 'score');
  return `<section id="catalog-filters" class="discover-bar" aria-label="Buscar y filtrar el catálogo">
    <div class="discover-search-row">
      <label class="search-box discover-search">${icon('search')}<input id="catalog-search" type="search" placeholder="${catalogState ? 'Busca entre ' + e(Number(catalogState.all_total).toLocaleString('es-MX')) + ' animes…' : 'Busca un anime…'}" aria-label="Buscar en todos los animes" maxlength="120" value="${e(f.search)}"></label>
      ${catalogSelect('order','Ordenar catálogo',orders)}
      <button class="button ghost catalog-more" data-action="catalog_more" aria-controls="catalog-advanced" aria-expanded="${catalogMore}">${icon('settings')}Filtros${advanced ? ` <span class="filter-count">${advanced}</span>` : ''}</button>
    </div>
    <div class="discover-chips" role="group" aria-label="Atajos del catálogo">
      ${homeChip('Todo','all','',!homeFiltered())}
      ${homeChip('En emisión','airing','currently_airing',f.airing === 'currently_airing')}
      ${HOME_CATEGORIES.filter(([c]) => categories.includes(c)).map(([c,label]) => homeChip(label,'category',c,f.category === c)).join('')}
      <span class="discover-chip-divider" aria-hidden="true"></span>
      ${genres.map(g => homeChip(g,'genre',g,f.include_genres.includes(g))).join('')}
    </div>
    ${catalogAdvanced()}<div class="discover-active">${catalogChips()}${typeof savedFilterView === 'function' ? savedFilterView() : ''}</div>
  </section>`;
}
function homeHero() {
  const rows = homeFeatured();
  if (!rows.length) return '';
  homeHeroIndex = ((homeHeroIndex % rows.length) + rows.length) % rows.length;
  const slides = rows.map((a,i) => {
    const active = i === homeHeroIndex, meta = [];
    if (a.active) meta.push('En emisión' + (a.weekday ? ' · ' + DAYS[a.weekday - 1] : ''));
    if (a.latest) meta.push('Episodio ' + a.latest);
    if (a.category) meta.push(a.category);
    const extra = [...(a.genres || []).slice(0,3)];
    if (a.mal_mean) extra.push('★ ' + Number(a.mal_mean).toFixed(1));
    const following = a.status && a.status !== 'none';
    return `<article class="home-slide ${active ? 'is-active' : ''}" data-ui-key="slide-${e(a.slug)}" role="group" aria-roledescription="destacado" aria-label="${i + 1} de ${rows.length}: ${e(a.title)}" ${active ? '' : 'inert aria-hidden="true"'}>
      <img class="home-slide-backdrop" src="${e(a.cover)}" alt="" decoding="async" ${i ? 'loading="lazy"' : ''}>
      <a class="home-slide-poster" href="#anime-${e(a.slug)}" data-open="${e(a.slug)}" tabindex="-1" aria-hidden="true"><img src="${e(a.cover)}" alt="" decoding="async" ${i ? 'loading="lazy"' : ''}></a>
      <div class="home-slide-copy">
        <p class="home-slide-eyebrow">${meta.map(e).join(' · ')}</p>
        <h2>${e(a.title)}</h2>
        ${extra.length ? `<p class="home-slide-tags">${extra.map(e).join(' · ')}</p>` : ''}
        ${a.synopsis ? `<p class="home-slide-synopsis">${e(a.synopsis)}</p>` : ''}
        <div class="home-slide-actions"><button class="button primary" data-open="${e(a.slug)}">${icon('play')}Ver ficha</button>${following ? `<button class="button ghost" data-open="${e(a.slug)}">${icon('check')}En tu biblioteca</button>` : `<button class="button ghost" data-action="follow" data-slug="${e(a.slug)}">${icon('plus')}Seguir</button>`}</div>
      </div>
    </article>`;
  }).join('');
  return `<section class="home-hero" data-ui-key="home-hero" aria-roledescription="carrusel" aria-label="Destacados de la temporada">
    <div class="home-hero-slides">${slides}</div>
    ${rows.length > 1 ? `<div class="home-hero-controls"><button class="icon-button" data-hero-step="-1" aria-label="Destacado anterior"><span aria-hidden="true">‹</span></button><div class="home-hero-dots">${rows.map((a,i) => `<button class="home-hero-dot ${i === homeHeroIndex ? 'selected' : ''}" data-hero-go="${i}" aria-label="Ver destacado ${i + 1}: ${e(a.title)}" aria-pressed="${i === homeHeroIndex}"></button>`).join('')}</div><button class="icon-button" data-hero-step="1" aria-label="Destacado siguiente"><span aria-hidden="true">›</span></button></div>` : ''}
  </section>`;
}
function homeRow(key, heading, items, {more = '', count = items.length, wide = false, body = ''} = {}) {
  if (!items.length && !body) return '';
  return `<section class="home-row ${wide ? 'home-row-wide' : ''}" data-ui-key="row-${key}" aria-labelledby="row-${key}-title">
    <header class="home-row-head"><h2 id="row-${key}-title">${e(heading)}${count ? ` <span class="home-row-count">${count}</span>` : ''}</h2>${more}<div class="home-row-arrows"><button class="icon-button" data-row-scroll="-1" aria-label="Ver anteriores de ${e(heading)}"><span aria-hidden="true">‹</span></button><button class="icon-button" data-row-scroll="1" aria-label="Ver siguientes de ${e(heading)}"><span aria-hidden="true">›</span></button></div></header>
    <div class="home-row-track">${body || items.map(a => card(a)).join('')}</div>
  </section>`;
}
function homeContinueCard(a) {
  const pct = Math.min(100, Math.max(0, Number(a.position) || 0) / Math.max(1, Number(a.duration) || 1) * 100);
  return `<article class="continue-card" data-ui-key="continue-${e(a.episode_id)}"><img src="${e(a.cover)}" alt="" loading="lazy"><div><strong>${e(a.title)}</strong><span>Capítulo ${e(a.number)}${a.position ? ' · ' + positionText(a.position) + ' / ' + positionText(a.duration) : ''}</span><div class="watch-progress" role="progressbar" aria-label="Progreso de reproducción" aria-valuemin="0" aria-valuemax="100" aria-valuenow="${Math.round(pct)}"><span style="width:${pct}%"></span></div></div><button class="continue-play icon-button" data-play="${e(a.episode_id)}" aria-label="Continuar ${e(a.title)}">${icon('play')}</button></article>`;
}
function homeLoadUpdated() {
  const user = state.user?.id ?? 0;
  if (homeUpdatedBusy || (homeUpdated && homeUpdatedUser === user)) return;
  homeUpdatedBusy = true;
  const sequence = ++homeUpdatedSequence;
  // Clave propia: así no cancela la consulta del catálogo completo (y viceversa).
  api('catalog', {order:'updated'}, true, {key:'home-updated'}).then(result => {
    if (sequence !== homeUpdatedSequence || user !== (state.user?.id ?? 0)) return;
    homeUpdated = result.catalog.items; homeUpdatedUser = user;
  }).catch(() => {
    if (sequence === homeUpdatedSequence) { homeUpdated = []; homeUpdatedUser = user; }
  }).finally(() => {
    if (sequence !== homeUpdatedSequence) return;
    homeUpdatedBusy = false;
    if (view === 'discover' && homeActive() && !homeFiltered() && !document.getElementById('dialog').open) render();
  });
}
function homeRows() {
  const h = typeof featureHome === 'undefined' ? null : featureHome, out = [];
  if (h?.continue?.length) out.push(homeRow('continue','Continúa donde lo dejaste',h.continue,{wide:true,more:'<button class="text-button" data-view="library">Mi biblioteca →</button>',body:h.continue.map(homeContinueCard).join('')}));
  const today = state.anime.filter(a => a.active && a.weekday === homeToday());
  out.push(homeRow('today','Estrenos de hoy',today,{more:'<button class="text-button" data-view="schedule">Horario semanal →</button>'}));
  if (homeUpdated === null || homeUpdatedUser !== (state.user?.id ?? 0)) queueMicrotask(homeLoadUpdated);
  const updated = homeUpdated && homeUpdatedUser === (state.user?.id ?? 0) ? homeUpdated : [];
  out.push(updated.length ? homeRow('updated','Recién actualizados',updated.map(a => state.anime.find(x => x.slug === a.slug) || a),{count:0,more:'<button class="text-button" data-home-more="updated">Ver todo →</button>'}) : homeUpdatedBusy ? `<section class="home-row" data-ui-key="row-updated" aria-busy="true"><header class="home-row-head"><h2>Recién actualizados</h2></header><div class="home-row-track">${Array.from({length:8},() => '<article class="catalog-skeleton"><div class="catalog-skeleton-poster"></div><span></span></article>').join('')}</div></section>` : '');
  const airing = state.anime.filter(a => a.active).sort((a,b) => (Number(b.updated_at)||0) - (Number(a.updated_at)||0)).slice(0, 24);
  out.push(homeRow('airing','En emisión esta temporada',airing,{count:state.anime.filter(a => a.active).length,more:'<button class="text-button" data-home-more="season">Ver todo →</button>'}));
  if (h?.total) {
    for (const [key,label,count,filter] of [['watching','Viendo en MyAnimeList',h.watching_count,'watching'],['planned','Por ver en MyAnimeList',h.planned_count,'plan_to_watch']])
      if (h[key]?.length) out.push(homeRow('mal-' + key,label,h[key],{count,more:`<button class="text-button" data-mal-filter="${filter}">Ver todos →</button>`,body:`<div class="card-grid personal-cards">${h[key].slice(0, 16).map(malTile).join('')}</div>`}));
  } else if (state.user && h)
    out.push('<section class="note-banner home-mal-banner"><span class="mal-logo">MAL</span><div><strong>Tu lista también tiene un lugar aquí.</strong><p>Conecta MyAnimeList o importa su XML para ver «Viendo» y «Por ver» en tu portada.</p></div><button class="button ghost" data-view="mal">Abrir mi lista MAL</button></section>');
  return out.join('');
}
function homeView() {
  const filtered = homeFiltered(), f = catalogFilters;
  const heading = filtered ? (f.search ? `Resultados para «${f.search}»` : 'Resultados') : 'Catálogo completo';
  return `<div class="home-page ${filtered ? 'is-filtered' : ''}">
    ${homeDiscoverBar()}
    ${filtered ? '' : homeHero() + homeRows()}
    <section id="catalog-section" class="catalog-section" aria-labelledby="catalog-section-title">
      <header class="catalog-section-head"><div><h2 id="catalog-section-title">${e(heading)}</h2><div class="catalog-count" role="status"><p>${catalogCount()}</p><span class="muted">${catalogBusy ? 'Buscando…' : catalogState ? 'Índice: ' + e(dateText(catalogState.updated_at)) : ''}</span></div></div>${state.user?.is_admin ? button('catalog_sync','Buscar novedades','refresh','','small ghost') : ''}</header>
      <div id="catalog-results" aria-live="polite" ${catalogBusy ? 'aria-busy="true"' : ''}>${catalogResults()}</div>
    </section>
    ${filtered || typeof appDownloadsView !== 'function' ? '' : appDownloadsView()}
  </div>`;
}
function homeHeroShow(index) {
  const hero = document.querySelector('.home-hero');
  if (!hero) return;
  const slides = [...hero.querySelectorAll('.home-slide')];
  if (!slides.length) return;
  homeHeroIndex = ((index % slides.length) + slides.length) % slides.length;
  slides.forEach((slide,i) => {
    const active = i === homeHeroIndex;
    slide.classList.toggle('is-active', active);
    slide.toggleAttribute('inert', !active);
    if (active) slide.removeAttribute('aria-hidden'); else slide.setAttribute('aria-hidden','true');
  });
  hero.querySelectorAll('.home-hero-dot').forEach((dot,i) => { dot.classList.toggle('selected', i === homeHeroIndex); dot.setAttribute('aria-pressed', String(i === homeHeroIndex)); });
}
function homeHeroTick() {
  if (homeHeroPaused || document.hidden || view !== 'discover' || document.getElementById('dialog')?.open) return;
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  homeHeroShow(homeHeroIndex + 1);
}
if (!homeHeroTimer) homeHeroTimer = setInterval(homeHeroTick, 8000);
document.addEventListener('pointerover', event => { homeHeroPaused = Boolean(event.target.closest?.('.home-hero')); });
document.addEventListener('focusin', event => { homeHeroPaused = Boolean(event.target.closest?.('.home-hero')); });
document.addEventListener('click', event => {
  const step = event.target.closest('[data-hero-step]'), go = event.target.closest('[data-hero-go]');
  if (step || go) { event.preventDefault(); homeHeroShow(go ? Number(go.dataset.heroGo) : homeHeroIndex + Number(step.dataset.heroStep)); return; }
  const scroll = event.target.closest('[data-row-scroll]');
  if (scroll) {
    event.preventDefault();
    const track = scroll.closest('.home-row')?.querySelector('.home-row-track');
    const inner = track?.querySelector('.personal-cards') || track;
    if (inner) inner.scrollBy({left: Number(scroll.dataset.rowScroll) * inner.clientWidth * .85, behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth'});
    return;
  }
  const chip = event.target.closest('[data-home-chip]'), more = event.target.closest('[data-home-more]');
  if (!chip && !more) return;
  event.preventDefault();
  const f = catalogFilters, value = chip?.dataset.value || '';
  if (more) {
    Object.assign(f, CATALOG_DEFAULTS, {include_genres:[], exclude_genres:[]});
    if (more.dataset.homeMore === 'updated') f.order = 'updated';
    if (more.dataset.homeMore === 'season') f.scope = 'season';
  } else if (chip.dataset.homeChip === 'all') Object.assign(f, CATALOG_DEFAULTS, {include_genres:[], exclude_genres:[]});
  else if (chip.dataset.homeChip === 'airing') f.airing = f.airing === value ? '' : value;
  else if (chip.dataset.homeChip === 'category') f.category = f.category === value ? '' : value;
  else if (chip.dataset.homeChip === 'genre') f.include_genres = f.include_genres.includes(value) ? f.include_genres.filter(g => g !== value) : [...f.include_genres, value].slice(0, 20);
  f.page = 1;
  catalogSequence++;
  catalogWriteRoute();
  render();
  loadCatalog();
  document.getElementById('catalog-filters')?.scrollIntoView({block:'start', behavior:'auto'});
});
// Al cambiar de cuenta, la fila «Recién actualizados» se vuelve a pedir.
document.addEventListener('season-account-reset', () => { homeUpdated = null; homeUpdatedBusy = false; homeUpdatedSequence++; });
// Sinopsis de la ficha: se muestra recortada y se despliega con un botón.
document.addEventListener('click', event => {
  const toggle = event.target.closest('[data-synopsis-toggle]');
  if (!toggle) return;
  const text = toggle.previousElementSibling, open = toggle.getAttribute('aria-expanded') !== 'true';
  text?.classList.toggle('is-open', open);
  toggle.setAttribute('aria-expanded', String(open));
  toggle.textContent = open ? 'Mostrar menos' : 'Leer más';
});
// Buscador de la cabecera: lleva al catálogo con la búsqueda escrita.
document.addEventListener('submit', event => {
  if (event.target.id !== 'header-search') return;
  event.preventDefault();
  const input = event.target.elements.q, value = input.value.trim().slice(0, 120);
  Object.assign(catalogFilters, CATALOG_DEFAULTS, {include_genres:[], exclude_genres:[], search:value});
  input.value = '';
  catalogSequence++;
  if (view !== 'discover') navigate('discover');
  else { catalogWriteRoute(); render(); }
  loadCatalog();
  window.scrollTo({top:0});
  document.getElementById('catalog-search')?.focus({preventScroll:true});
});
