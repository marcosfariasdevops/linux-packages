// Turns the page into tabs: without this script every distro, app and interface is on the page, one after the other.
const all = (selector, root = document) => [...root.querySelectorAll(selector)];

// Shows, inside root, the parts made for the chosen value of a kind (distro, app or interface)
function choose(kind, value, root = document) {
  for (const tab of all(`[role=tab][data-${kind}]`, root)) {
    const on = tab.dataset[kind] === value;
    tab.setAttribute('aria-selected', on);
    tab.tabIndex = on ? 0 : -1;
  }
  const attribute = `data-for-${kind}`;
  for (const part of all(`[${attribute}]`, root)) part.hidden = part.getAttribute(attribute) !== value;
}

document.documentElement.classList.add('js');
for (const hidden of all('.tabs, .copy')) hidden.hidden = false;

for (const list of all('.tabs')) {
  const tabs = all('[role=tab]', list);
  const [kind] = Object.keys(tabs[0].dataset);
  // why: the interface is chosen per app, the distro and the app for the whole page
  const root = kind === 'interface' ? list.closest('.tile') : document;
  const select = (tab) => {
    choose(kind, tab.dataset[kind], root);
    if (kind === 'app') history.replaceState(null, '', `#${tab.dataset.app}`);
  };
  list.addEventListener('click', (event) => {
    const tab = event.target.closest('[role=tab]');
    if (tab) select(tab);
  });
  list.addEventListener('keydown', (event) => {
    const at = tabs.indexOf(document.activeElement);
    const to = { ArrowRight: at + 1, ArrowLeft: at - 1, Home: 0, End: tabs.length - 1 }[event.key];
    if (to === undefined) return;
    event.preventDefault();
    const tab = tabs[(to + tabs.length) % tabs.length];
    tab.focus();
    select(tab);
  });
  choose(kind, tabs[0].dataset[kind], root);
}

// A link to #usbguard-gui opens that app's tab
function openLinked() {
  const tab = all('[role=tab][data-app]').find((t) => `#${t.dataset.app}` === location.hash);
  if (tab) choose('app', tab.dataset.app);
}
addEventListener('hashchange', openLinked);
openLinked();

for (const button of all('.copy')) {
  button.addEventListener('click', async () => {
    const code = button.parentElement.querySelector('code');
    try {
      await navigator.clipboard.writeText(code.textContent);
      button.textContent = 'Copied';
    } catch {
      getSelection().selectAllChildren(code);
      button.textContent = 'Press Ctrl+C';
    }
    setTimeout(() => { button.textContent = 'Copy'; }, 2000);
  });
}
