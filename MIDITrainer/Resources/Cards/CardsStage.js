(function () {
	if (window.__cardsStage) return;

	const post = (message) => window.webkit.messageHandlers.cardsStage.postMessage(message);
	const isRendered = (path) => {
		const root = document.getElementById('root');
		return location.pathname === path && root && root.childElementCount > 0;
	};
	const navigate = (path) => {
		history.replaceState(history.state, '', path);
		window.dispatchEvent(new PopStateEvent('popstate', { state: history.state }));
	};

	let attempt = 0;
	const settle = (path, id, deadline, wasRendered) => {
		if (id !== attempt) return;
		if (wasRendered && isRendered(path)) return reveal(path);
		if (Date.now() > deadline) return post({ lost: location.pathname.startsWith('/auth') });
		const rendered = isRendered(path);
		if (location.pathname !== path) navigate(path);
		setTimeout(() => settle(path, id, deadline, rendered), 50);
	};
	const reveal = (path) => {
		let sent = false;
		const send = () => {
			if (sent) return;
			sent = true;
			post({ path });
		};
		requestAnimationFrame(() => requestAnimationFrame(send));
		setTimeout(send, 300);
	};

	const isAttempt = (method, url) => {
		try {
			const { pathname } = new URL(String(url), location.href);
			return String(method).toUpperCase() === 'POST' && pathname.endsWith('/attempts');
		} catch {
			return false;
		}
	};

	const open = XMLHttpRequest.prototype.open;
	XMLHttpRequest.prototype.open = function (method, url) {
		if (isAttempt(method, url)) {
			this.addEventListener('load', () => {
				if (this.status >= 200 && this.status < 300) post({ played: true });
			});
		}
		return open.apply(this, arguments);
	};

	const fetch = window.fetch;
	window.fetch = function (input, init) {
		const response = fetch.apply(window, arguments);
		const request = input instanceof Request ? input : null;
		if (isAttempt(init?.method ?? request?.method ?? 'GET', request?.url ?? input)) {
			response.then((result) => result.ok && post({ played: true }), () => {});
		}
		return response;
	};

	const metronome = () => document.querySelector('nav [role="button"]')?.parentElement;
	const settingsButton = () =>
		document.querySelector('nav svg path[d^="M9.594"]')?.closest('[tabindex]') ??
		document.querySelector('nav a[href$="/list"] ~ [tabindex]');

	let bpm = null;
	let reported = '';
	const readBpm = () => {
		for (const paragraph of document.querySelectorAll('p')) {
			const match = /(\d+) bpm\b/.exec(paragraph.textContent);
			if (match) return Number(match[1]);
		}
		return bpm;
	};
	const reportMetronome = () => {
		const toggle = metronome();
		bpm = readBpm();
		const state = toggle ? { on: !toggle.hasAttribute('title'), bpm } : null;
		const json = JSON.stringify(state);
		if (json === reported) return;
		reported = json;
		post({ metronome: state });
	};

	let pending = false;
	const scheduleReport = () => {
		if (pending) return;
		pending = true;
		setTimeout(() => {
			pending = false;
			reportMetronome();
		}, 50);
	};
	new MutationObserver(scheduleReport).observe(document, {
		subtree: true,
		childList: true,
		characterData: true,
		attributes: true,
		attributeFilter: ['title'],
	});

	window.__cardsStage = {
		go(path) {
			const id = (attempt += 1);
			bpm = null;
			reported = '';
			if (location.pathname !== path) navigate(path);
			setTimeout(() => settle(path, id, Date.now() + 8000, false), 30);
			scheduleReport();
		},
		toggleMetronome() {
			metronome()?.click();
		},
		openSettings() {
			settingsButton()?.click();
		},
	};
})();
