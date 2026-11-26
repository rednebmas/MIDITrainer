(function () {
	if (window.__cardsChrome) return;
	window.__cardsChrome = true;

	const style = document.createElement('style');
	style.textContent = `
		html, body, #root, .bg-app { background: transparent !important; }
		nav, button[aria-label="Report a bug"] { display: none !important; }
		* {
			overscroll-behavior: none !important;
			-webkit-tap-highlight-color: transparent;
			-webkit-touch-callout: none;
		}
		body { -webkit-user-select: none; user-select: none; }
		input, textarea { -webkit-user-select: text; user-select: text; }
	`;
	document.documentElement.appendChild(style);

	document.addEventListener('DOMContentLoaded', function () {
		const viewport = document.querySelector('meta[name="viewport"]');
		if (viewport) {
			viewport.setAttribute(
				'content',
				'width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no',
			);
		}
	});

	const hideDebugLine = (root) => {
		for (const element of [root, ...root.querySelectorAll('div')]) {
			if (element.firstChild?.nodeValue?.startsWith('tooLongTime:')) {
				element.style.display = 'none';
			}
		}
	};
	new MutationObserver((records) => {
		for (const record of records) {
			for (const node of record.addedNodes) {
				if (node instanceof Element) hideDebugLine(node);
			}
		}
	}).observe(document, { childList: true, subtree: true });
})();
