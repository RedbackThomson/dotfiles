// Linear.app claims only the linear:// scheme (no https URL handler), so issue
// links are rewritten to it before being handed over.
const isLinearIssue = (url) =>
  url.host === "linear.app" && /^\/[^/]+\/issue\//.test(url.pathname);

export default {
  defaultBrowser: "Zen",
  rewrite: [
    {
      match: isLinearIssue,
      url: (url) => new URL(`linear:/${url.pathname}${url.search}${url.hash}`),
    },
  ],
  handlers: [
    {
      match: (url) => url.protocol === "linear:",
      browser: "Linear",
    },
  ],
};
