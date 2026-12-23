// Connect on launch. Quickstart only fires after an earlier session connected,
// which a throwaway profile never has; the second pref stands in for that.
user_pref("torbrowser.settings.quickstart.enabled", true);
user_pref("extensions.torlauncher.prompt_at_startup", false);
// Updates come from a new image; a session is thrown away before one would matter
user_pref("app.update.auto", false);
// Every session is a first run, so the "display language" bar would always show
user_pref("intl.language_notification.shown", true);
