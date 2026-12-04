# Security exceptions

The vulnerability ratchet: no new high or critical findings get merged. Anything accepted anyway is listed here. This list may only shrink between releases unless the release owner approves an addition. **Expired entries fail the build again.**

Each scanner-level suppression (`.trivyignore`, CodeQL dismissal, etc.) references its entry ID here in a comment.

| ID | Finding (CVE / rule) | Component | Severity / KEV / EPSS | Why accepted | Compensating control | Owner | Expires |
|---|---|---|---|---|---|---|---|
| EX-001 | [CVE-YYYY-NNNNN] | [package@version] | [High / not KEV / 0.4%] | [not reachable: function unused] | [WAF rule X] | [name] | YYYY-MM-DD |
