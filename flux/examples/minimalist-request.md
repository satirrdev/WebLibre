# Example Agent Session (PRD §37)

User: "Bikin Flux minimalis. Address bar di bawah, tab jadi carousel,
sembunyikan navigation bar, pakai tema gelap transparan."

Agent workflow (FluxAgent.run):
1. Intent parsing -> components: address-bar, tabs, navigation-bar, theme
2. read_config("ui") -> current ui.xml
3. create_config_patch:
   - address-bar.position = bottom
   - tabs.style = carousel
   - navigation.visible = false
   - theme.ref = dark
4. validate_xml -> schema valid, runtime compatible
5. preview_ui -> ASCII preview + diff, Risk: Low
6. Approval (Modify permission; not Sensitive, no privacy file touched)
7. apply_config_patch -> atomic write + history entry
8. reload_ui -> hot reload (all changes are UI-only, no restart)
9. Verification -> re-read config, values match patch
10. Commit. Rollback available to previous history entry.
