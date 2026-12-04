# Ops and IT interview questions

For the client's IT or operations people. Same rules as every SME session: open questions, no suggested answers, ask for real examples and real documents. These feed the infrastructure branch of the design grill.

## Hosting and environments
- Walk me through how the last new application went live here. Who was involved, and what did each person need?
- Where do applications like this one run today? What would make that a bad fit for this one?
- Which environments do you expect before production? Who can access each?

## Identity and access
- How do people sign in to internal applications today? Which identity provider, and who administers it?
- How do applications get credentials to reach other systems? What has gone wrong with that before?
- Who is allowed to reach production systems, and how?

## Network and integrations
- Which systems will this need to talk to? Where do they sit on the network?
- What does it take to open a firewall rule, and how long does it usually take?

## Change and release
- Walk me through the last change that went to production. What approvals did it need?
- Are there change windows or freeze periods? What happens in an emergency?

## Operations
- When something breaks at night, what happens? Who gets called?
- What do you need to see to know an application is healthy?
- Where do logs go today, and who reads them?

## Data and recovery
- How long must data be kept, and where may it be stored?
- Tell me about the last time something had to be restored. How long did it take, and how long was acceptable?

## Cost and constraints
- Is there a budget or a cost owner for the hosting?
- What security standards or questionnaires must the application pass? Can we see the last one?

## Artifacts to request
Hosting standards, network diagrams, the security questionnaire, the change-process document, an example runbook, backup policy, the identity provider's app-registration process.
