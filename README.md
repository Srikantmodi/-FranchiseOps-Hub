# -FranchiseOps-Hub
FranchiseOps Hub: Multi-Outlet Franchise Operations, Royalty and Store Compliance Platform

## Project Links

| Project Implementation Document | [Open document](https://docs.google.com/document/d/1yyrropc5YSVn0oJZa4uyhc2MvQHpzUZJryralAVsrPA/edit?usp=sharing) |
| Problem Statement Document | [Open document](https://docs.google.com/document/d/1Jkz0MupSu21UsgCADh6SdIJkBjQ6-p1menib2VYB-JE/edit?usp=sharing) |
| Demo Video Folder | [Open folder](https://drive.google.com/drive/folders/1GEpssU1UaswEOTzDsLMKladVUjAF9Om_?usp=drive_link) |

## Student Details

- Name: SRIKANT MODI
- Institution: Vignana Bharathi Institute of Technology (VBIT), Hyderabad
- Program: SmartBridge Salesforce Training

## Project Overview

A Salesforce solution for franchise headquarters that controls protected territories, calculates royalties under different contract plans, runs store audits with legal cure notices, and automatically pauses expansion for non-compliant franchisees. It is built on Salesforce (Developer Edition with Agentforce).

Capstone project (Own Project track), TCS Salesforce placement drive via SmartBridge SkillWallet.
Author: Srikanth (Srikant Modi). Submitted 6 December 2026.

> **Scope note.** The company in the demo (Zestora Brands) is fictional. All data is synthetic, the billing ERP is a mock running in a second Salesforce org, and the royalty rates are sample values. This project is for assessment and is not for production use.

---

## Table of contents

1. [The business problem](#1-the-business-problem)
2. [What the platform does](#2-what-the-platform-does)
3. [Architecture](#3-architecture)
4. [Data model: objects and fields](#4-data-model-objects-and-fields)
5. [Relationships](#5-relationships)
6. [Custom Metadata (configuration as data)](#6-custom-metadata-configuration-as-data)
7. [Security model](#7-security-model)
8. [Declarative automation: validation rules, flows, approval](#8-declarative-automation)
9. [Apex: classes by layer](#9-apex-classes-by-layer)
10. [Key flows end to end](#10-key-flows-end-to-end)
11. [ERP integration (mock)](#11-erp-integration-mock)
12. [Lightning Web Components](#12-lightning-web-components)
13. [Reports and dashboard](#13-reports-and-dashboard)
14. [Agentforce](#14-agentforce)
15. [Testing and quality](#15-testing-and-quality)
16. [Repository structure](#16-repository-structure)
17. [Setup and deployment (Windows / PowerShell)](#17-setup-and-deployment-windows--powershell)
18. [Demo data and demo reset](#18-demo-data-and-demo-reset)
19. [Known limits](#19-known-limits)
20. [Technology summary](#20-technology-summary)

---

## 1. The business problem

A franchisor with many outlets across several regions runs into four recurring problems. Each one is a problem statement in the project documents.

| ID | Problem | How the platform answers it |
|---|---|---|
| P1 | Territories get oversold. Two managers approve outlets in the same PIN zone at the same moment and the zone ends up over its limit. | Row-locking Apex enforces a hard maximum number of outlets per zone, even under concurrent saves. |
| P2 | Royalties are calculated by hand with different plans per agreement, and late payers are penalised inconsistently. | A metadata-driven royalty engine, a nightly idempotent late-penalty batch and an automatic expansion block for franchisees who are badly overdue. |
| P3 | Store audits do not lead to action. Failed audits get no follow-up and nobody is held to a deadline. | Weighted audits, an automatic cure notice on failure, scheduled warning and Legal Default escalation, and auditor-only sharing. |
| P4 | Finance and operations cannot see one picture, and billing data has to be re-keyed into the ERP. | A Lightning console, reports and a dashboard, plus an ERP invoice sync with retry. |

### Personas

| Persona | What they do in the system | Who plays it in a Developer Edition org |
|---|---|---|
| VP of Franchise Operations (executive) | Oversees the network, maintains royalty plans in metadata, schedules audits, approves waivers above 50,000 and reads the dashboard | System Administrator |
| Regional Expansion Manager, South | Evaluates outlet applications, approves territory slots in South, manages renewals and requests fee waivers | Test User A (Salesforce licence) |
| Regional Expansion Manager, North | Does the same work for North | Test User B (Salesforce Platform licence) |
| Field Quality Auditor | Performs assigned audits, scores checklist items, locks audits and resolves cure notices | Test User C (Salesforce Platform licence) |
| Finance and Royalty Controller | Loads sales and payments, reviews statements, triggers the ERP sync and approves waivers up to 50,000 | Test User D (Salesforce Platform licence) |
| Legal and Compliance Reviewer (read-only) | Reads Legal Default cure notices and the related records, and cannot change them | Test User D, through the `Legal_Compliance_Group` |

---

## 2. What the platform does

- **Protected territories.** A zone can never exceed its maximum outlets. The check is done in a before-trigger under a row lock, and the counter is recounted after commit (two-phase counter).
- **Royalty engine.** FLAT, SLAB and MINGUARANTEE plans are read from Custom Metadata and run through a strategy pattern. Every statement carries a human-readable explanation in `Calculation_Notes__c`.
- **Nightly late-penalty batch.** It is idempotent: the penalty is assigned, never added, so a re-run gives the same result. Penalty tiers come from Custom Metadata.
- **Expansion block.** A franchisee is blocked from opening new outlets when it has a Critical cure notice or a statement overdue by 60 days or more. The block is recalculated in Apex, never in a flow.
- **Store audits.** Checklist items carry weights. Roll-up summaries compute the score, the critical-fail count and the grade. A locked audit is immutable except for users holding the `Can_Reopen_Audit` custom permission.
- **Cure notices with scheduled escalation.** A failed audit creates a notice. Scheduled paths send a warning 48 hours before the deadline and escalate to Legal Default at the deadline.
- **Apex managed sharing.** The assigned auditor gets Edit access to an audit while it is open and Read when it is locked, through the row cause `Rotating_Auditor__c`. The share is removed on reassignment.
- **Waiver approval.** Finance reviews every waiver. The VP approves only when the amount exceeds 50,000. The record is locked while pending, and a requester can never approve.
- **Outlet contact roles.** A junction object records who plays which role (owner, manager, licence holder, emergency contact) at which outlet.
- **Scheduled renewals.** A daily flow creates renewal tasks for licences that expire within 60 days.
- **Outlet application screen flow.** It runs an advisory eligibility check before the outlet is created.
- **ERP invoice sync.** A Named Credential, a Queueable and a Finalizer with a retry limit of 2, against a mock ERP in a second org.
- **Lightning Web Component console** with filters, a deep-dive modal and live refresh from a platform event.
- **Reports and a dashboard** for network health.
- **Agentforce employee agent** (FranchiseOps Copilot) with a grounded notice-drafting prompt template.

---

## 3. Architecture

### 3.1 Layers

```
 UI            LWC console  |  Screen flow  |  Reports & dashboard  |  Agentforce agent
                         │
 Automation    Record-triggered flows (before/after save)  |  Scheduled flows  |  Approval process
                         │
 Triggers      One-line triggers  ──►  TriggerHandler (abstract base: bypass + recursion guard)
                         │
 Handlers      Outlet | Agreement | Statement | StoreAudit | CureNotice trigger handlers
                         │
 Services      TerritoryCapacityService | ExpansionBlockService | RoyaltyCalculatorService
               AuditSharingService | ErpSyncService | ErrorLogService | ComplianceSettings
                         │
 Selectors     Centralised SOQL (user-mode methods and explicit ...System methods)
                         │
 Data          Standard objects (Franchisee, Contact) + 10 custom objects + 4 Custom Metadata types
                         │
 Async         Batch (overdue)  |  Queueable + Finalizer (ERP)  |  Platform event (UI refresh)
```

### 3.2 Design rules

1. **Trigger, handler, service, selector.** Each trigger is one line that hands over to a handler. Handlers hold the orchestration. Services hold business rules. Selectors hold SOQL. No layer reaches past the one beneath it.
2. **One abstract `TriggerHandler`.** It provides context routing, a bypass switch (the custom permission `Bypass_Automation`, used by the demo-reset script and data loads) and an `onlyUnprocessed` recursion guard.
3. **Logic lives in one place.** Declarative tools do field stamping, notifications and scheduled paths. Apex does counting, locking, rounding and sharing. The expansion-block calculation is in Apex only, never duplicated in a flow.
4. **Configuration as data.** Rates, slabs, penalty tiers and thresholds are Custom Metadata, so an admin can change them with a deployment rather than a code change.
5. **Strategy pattern for royalties.** Adding a plan means adding one class and one metadata row.
6. **Sharing-aware by default.** Every selector declares its mode. Only four classes run `without sharing`, and each is justified in section 7.4.
7. **Faults are never silent.** Every flow fault connector calls the shared subflow `Subflow_Log_System_Error`, and Apex failures call `ErrorLogService`. Both write to `Error_Integration_Log__c`.
8. **Bulk-safe everywhere.** Collections only, no DML or SOQL in loops, and a 200-record bulk test for every trigger path.

### 3.3 Territory capacity (concurrency control)

The capacity check is a two-phase counter.

1. **Before insert or update.** `TerritoryCapacityService` selects the affected zones with `FOR UPDATE`, in Id order so two transactions cannot deadlock. It then compares the slots already held plus the incoming outlets against the zone maximum. Any outlet that does not fit gets a row-level error.
2. **After insert, update or delete.** The same service recounts `Occupied_Slots__c` with aggregate `COUNT()` SOQL and writes the value back.

Statuses that hold a slot are Territory Approved, Fit-Out, Active and Suspended. Site Applied, Rejected and Terminated do not hold one. Fit-out therefore cannot oversell a zone, and suspension does not free the slot.

Bulk proof: 200 outlets sent into a zone with 50 free slots give 50 accepted and 150 rejected.

### 3.4 Royalty engine (strategy pattern)

```
 IRoyaltyCalculator                (interface)
        ▲
 RoyaltyStrategyBase               (abstract: half-up rounding, ad fund, calculation notes)
        ▲
 FlatRoyaltyStrategy | VolumeSlabRoyaltyStrategy | MinGuaranteeRoyaltyStrategy
```

- `RoyaltyCalculatorService` reads the agreement's `Royalty_Plan_Code__c`, finds the matching `Royalty_Plan_Rule__mdt` row and instantiates the class named in `Strategy_Class__c` with `Type.forName(...)`. A new plan therefore needs no change to the service.
- The base class applies half-up rounding, adds the ad-fund percentage and writes the explanation text.
- `RoyaltyStatementTriggerHandler` calls the service when gross sales are set or changed.
- Sample plans: FLAT is 5% royalty and 2% ad fund. SLAB is 6% up to 500k, 5% from 500k to 1M and 4% above 1M, with a 2% ad fund. MINGUARANTEE is 6% royalty and 2% ad fund with a monthly minimum.

### 3.5 Overdue batch

`OverdueRoyaltyBatch` is `Database.Batchable` and `Database.Stateful`, with scope 200.

- It selects unpaid statements past their due date.
- It computes days overdue and **assigns** the penalty from the matching `Late_Penalty_Tier__mdt` row (6 to 15 days 1%, 16 to 30 days 2%, 31 days and above 3%). Assigning rather than adding makes the job idempotent.
- State carried across chunks collects the affected franchisees.
- `finish()` recalculates the expansion block once for those franchisees.
- `OverdueRoyaltyBatchScheduler` is a `Schedulable` that runs the batch with cron `0 0 1 * * ?` (every day at 01:00).

### 3.6 Asynchronous processing and events

| Mechanism | Used for | Why |
|---|---|---|
| Schedulable + Batch (`OverdueRoyaltyBatch`) | Nightly penalties | Chunked work (scope 200) with `Database.Stateful` to carry the franchisee set into `finish()` |
| Queueable (`ErpInvoiceSyncQueueable`) | ERP callouts | Allows callouts, runs outside the user's transaction and takes chunks of 20 |
| Finalizer (`ErpSyncFinalizer`) | Retry and failure handling | It runs even when the Queueable fails, so it can retry up to 2 times and then log |
| Scheduled flow paths | Cure notice warning and escalation | Time-based, and each path re-checks that the notice is still Open |
| Platform event (`Outlet_Compliance_Updated__e`) | Console refresh | Published after commit, so the UI updates without polling |

`Outlet_Compliance_Updated__e` is published after commit by the audit and cure-notice flows (event types such as `AUDIT_LOCKED` and `CURE_NOTICE_CHANGED`). The console subscribes to it and refreshes with a debounce. The event carries record Ids only, never amounts or personal data, because platform events do not enforce record sharing.

### 3.7 Flow or Apex: where each rule lives

| Requirement | Built with | Why |
|---|---|---|
| Stamp region, due date and period key | Before-save flow (FL-01 to FL-03) | It edits the triggering record with no extra DML, and an admin can change it |
| Outlet grade and cure notice creation | After-save flow (FL-04) | Straightforward record creation with fault handling |
| Warning and Legal Default timing | Scheduled paths (FL-05) | They run at a time relative to `Fix_Deadline__c`, with no code |
| Waiver sign-off | Approval process | It has built-in locking, a step chain and approval history |
| Territory capacity limit | Apex with `FOR UPDATE` | A flow cannot lock rows, so two users could oversell the last slot |
| Royalty calculation | Apex strategy classes plus Custom Metadata | It needs rounding, slabs and several plans, and must be unit-tested |
| Expansion block calculation | Apex (`ExpansionBlockService`) only | One place for the logic, so a flow can never contradict it |
| Auditor access | Apex managed sharing | The assigned user changes, and a sharing rule cannot follow a user lookup |

---

## 4. Data model: objects and fields

The model has **10 custom objects** and uses the standard objects Account (renamed Franchisee), Contact and User. The object **Outlet Contact Role** is the junction object.

![Entity relationship diagram](docs/erd.png)

*Figure: 10 custom objects, 4 master-detail relationships (solid lines), 9 lookup relationships (dashed lines) and 1 junction object.*

| Object | API name | Purpose | Key fields and notes |
|---|---|---|---|
| Franchisee | `Account` | The franchisee group that owns outlets | `Franchisee_Code__c` (unique external ID), `GST_Number__c`, `Region__c` (North, South), `Expansion_Blocked__c` and `Expansion_Block_Reason__c` (system-maintained), `Total_Active_Outlets__c` (Apex count) |
| Territory Zone | `Territory_Zone__c` | A protected PIN or micro-zone with a capacity | `Zone_PIN_Code__c` (unique external ID), `City_Region__c`, `Max_Allowed_Outlets__c`, `Occupied_Slots__c` (Apex count), `Remaining_Slots__c` (formula) |
| Franchise Outlet | `Franchise_Outlet__c` | A single store | `Outlet_Code__c` (unique external ID), `Status__c`, `Region__c`, `Suspension_Reason__c`, `Suspended_On__c`, `License_Verified__c`, `Franchise_Fee_Paid__c`, `Regulatory_License_Expiry__c`, `Latest_Audit_Grade__c`, `Latest_Audit_Score_Pct__c`, `Renewal_Task_Created__c`; record types per format (Flagship Store, Express Kiosk, Cloud Kitchen) |
| Franchise Agreement | `Franchise_Agreement__c` | The contract for an outlet; one Active at a time | `Start_Date__c`, `End_Date__c`, `Royalty_Plan_Code__c`, `Minimum_Monthly_Guarantee__c`, `Renewal_Task_Created__c` |
| Royalty Statement | `Royalty_Statement__c` | A monthly bill for an outlet | `POS_Period_Key__c` (unique external ID), `Billing_Month__c`, `Gross_Sales__c`, `Calculated_Royalty__c`, `Late_Penalty__c`, `Approved_Waiver_Total__c` (roll-up), `Net_Payable__c`, `Due_Date__c`, `Region__c`, `Calculation_Notes__c`, `ERP_Sync_Status__c`, ERP invoice reference |
| Royalty Waiver | `Royalty_Waiver__c` | A request to forgive part of a statement | `Requested_Amount__c`, `Justification__c`, `Status__c` (Draft, Pending Approval, Approved, Rejected) |
| Store Audit | `Store_Audit__c` | A weighted inspection of one outlet | `Audit_Ref__c` (unique external ID), `Audit_Status__c` (Scheduled, In Progress, Locked), `Audit_Date__c`, `Assigned_Auditor__c` (User lookup), `Score_Pct__c`, `Critical_Fail_Count__c`, `Checklist_Item_Count__c`, `Region__c` |
| Audit Checklist Item | `Audit_Checklist_Item__c` | One scored check inside an audit | weight, result, critical flag; feeds the audit roll-ups |
| Cure Notice | `Cure_Notice__c` | A corrective-action order after a failed audit | `Reason__c` (Critical Safety Failure, Low Audit Score), `Severity__c` (Standard, Critical, Legal Default), `Fix_Deadline__c`, `Resolution_Status__c`, `Resolution_Notes__c`, `Legal_Escalated_On__c` |
| Outlet Contact Role (junction) | `Outlet_Contact_Role__c` | Links an outlet to the people who hold roles there | `Outlet__c` (Master-Detail → Franchise Outlet), `Contact__c` (Master-Detail → Contact), `Role__c` (Franchise Owner, Outlet Manager, Licence Holder, Emergency Contact), `Is_Primary__c` |
| Error / Integration Log | `Error_Integration_Log__c` | A standalone log of every flow, Apex or callout failure | `Source__c`, `Severity__c`, message, `Related_Record_Id__c` (text) |

### External IDs

External IDs exist so Data Loader upserts are repeatable.

| External ID field | Object | Used for |
|---|---|---|
| `Franchisee_Code__c` | Franchisee | Upsert of franchisee groups, and the key that links outlets in the seed data |
| `Zone_PIN_Code__c` | Territory Zone | Upsert of zones |
| `Outlet_Code__c` | Franchise Outlet | Upsert of outlets, and the prefix of the statement period key |
| `POS_Period_Key__c` | Royalty Statement | One statement per outlet per month, so a reload cannot create duplicates |
| `Audit_Ref__c` | Store Audit | Upsert of audits |

Duplicate management on Franchisee uses two matching and duplicate rules: **GST Match** and **Name City Match**.

---

## 5. Relationships

The model has 4 Master-Detail relationships (including the 2 that form the junction object) and 9 Lookup relationships between custom objects, plus one standalone log object.

```
 Account (Franchisee) 1 ──< N Franchise_Outlet__c            Lookup (required)
 Territory_Zone__c    1 ──< N Franchise_Outlet__c            Lookup (required)
 Franchise_Outlet__c  1 ──< N Franchise_Agreement__c         Lookup (one Active at a time)
 Franchise_Outlet__c  1 ──< N Royalty_Statement__c           Lookup
 Franchise_Agreement__c 1 ─< N Royalty_Statement__c          Lookup
 Royalty_Statement__c 1 ──< N Royalty_Waiver__c              MASTER-DETAIL  (roll-up)
 Franchise_Outlet__c  1 ──< N Store_Audit__c                 Lookup
 User                 1 ──< N Store_Audit__c                 Lookup (Assigned_Auditor__c)
 Store_Audit__c       1 ──< N Audit_Checklist_Item__c        MASTER-DETAIL  (roll-ups)
 Store_Audit__c       1 ──< N Cure_Notice__c                 Lookup
 Franchise_Outlet__c  1 ──< N Cure_Notice__c                 Lookup
 Franchise_Outlet__c  1 ──< N Outlet_Contact_Role__c         MASTER-DETAIL  (junction, first parent)
 Contact              1 ──< N Outlet_Contact_Role__c         MASTER-DETAIL  (junction, second parent)
 Error_Integration_Log__c                                    Standalone (Related_Record_Id__c text)
```

### Why each relationship was chosen

| Relationship | Type | Why |
|---|---|---|
| Royalty Statement → Royalty Waiver | Master-Detail | A waiver cannot exist without its statement, and it needs a roll-up of approved amounts |
| Store Audit → Audit Checklist Item | Master-Detail | Every item belongs to one audit, and the roll-ups give score, critical fails and item count |
| Franchise Outlet → Outlet Contact Role | Master-Detail (junction, first parent) | A contact role cannot exist without its outlet, and it inherits the outlet's sharing |
| Contact → Outlet Contact Role | Master-Detail (junction, second parent) | The same record belongs to one Contact, so one person can hold roles at several outlets and one outlet can have several people |
| Franchisee → Franchise Outlet | Lookup (required) | An outlet can move between groups, and deleting an Account must not cascade into outlets |
| Territory Zone → Franchise Outlet | Lookup (required) | Capacity is enforced by Apex, so a roll-up is not needed |
| Franchise Outlet → Franchise Agreement | Lookup | A contract has its own owner and life cycle, and only one agreement is Active at a time |
| Franchise Outlet → Royalty Statement | Lookup | Financial records need their own Private sharing for Finance |
| Franchise Agreement → Royalty Statement | Lookup | The agreement decides the royalty plan |
| Franchise Outlet → Store Audit | Lookup | Audits need separate visibility for auditors and must survive outlet changes |
| User → Store Audit (`Assigned_Auditor__c`) | Lookup | The auditor changes over time, and the Apex share row follows this lookup |
| Store Audit → Cure Notice | Lookup | A notice can outlive a reopened audit and is shared separately with Legal |
| Franchise Outlet → Cure Notice | Lookup | The notice suspends and reinstates the outlet, but is a legal record with its own sharing |
| Error / Integration Log | Standalone | One log serves flows, Apex and callouts across every object, so it cannot sit under one parent |

### The junction object

An outlet depends on several people: the franchise owner, the outlet manager, the licence holder and an emergency contact. One person can also hold a role at more than one outlet. This is a many-to-many relationship, which Salesforce models with a junction object. `Outlet_Contact_Role__c` has two Master-Detail relationships, one to Franchise Outlet and one to Contact. Each record is one person in one role at one outlet. Because both parents are Master-Detail, a record is deleted when either parent is deleted, and a user sees it only when they can see both parents.

### Roll-ups and Apex-maintained counts

| Field | Object | How it is calculated | Why |
|---|---|---|---|
| `Approved_Waiver_Total__c` | Royalty Statement | Roll-up summary (SUM of approved waivers) | Master-Detail, so a roll-up is available |
| `Score_Pct__c`, `Critical_Fail_Count__c`, `Checklist_Item_Count__c` | Store Audit | Roll-up summaries over checklist items | Master-Detail, so a roll-up is available |
| `Occupied_Slots__c` | Territory Zone | Apex aggregate `COUNT()` after commit | Lookup relationship, so no roll-up exists |
| `Total_Active_Outlets__c` | Franchisee (Account) | Apex aggregate `COUNT()` after commit | Lookup relationship, so no roll-up exists |

---

## 6. Custom Metadata (configuration as data)

| Type | Purpose | Sample records |
|---|---|---|
| `Royalty_Plan_Rule__mdt` | Maps a plan code to its strategy class and rates | FLAT, SLAB, MINGUARANTEE |
| `Royalty_Slab__mdt` | Tiered rates for the SLAB plan | 0 to 500k at 6%, 500k to 1M at 5%, above 1M at 4% |
| `Late_Penalty_Tier__mdt` | Penalty percentage by days overdue | 6 to 15 days 1%, 16 to 30 days 2%, 31+ days 3% |
| `Compliance_Setting__mdt` | Platform thresholds (record `Default`) | audit pass 70%, cure notice window 14 days, warning 48 hours, overdue block 60 days, grace 5 days, payment terms 15 days, expiry alert 60 days, ERP retries 2 |

`ComplianceSettings` is the Apex accessor, so no class reads these types directly.

Two values cannot be read from metadata and are written as literals. The scheduled-path offsets in FL-05 are fixed in the flow, so `Cure_Warning_Hours__c` documents the 48 hours and must be changed together with the path. The 50,000 waiver threshold is in the approval criteria, because approval processes cannot read Custom Metadata.

---

## 7. Security model

### 7.1 Sharing

| Layer | What it controls | Used in this project |
|---|---|---|
| Organisation-wide default | The floor of record access | Private on all custom objects and on Franchisee |
| Role hierarchy | Managers see what their reports see | VP Franchise Operations on top with four direct reports |
| Criteria-based sharing rules | Extra access by region or function | 13 rules (SR-01 to SR-13), shared to public groups |
| Apex managed sharing | Access that follows a changing user | `Rotating_Auditor__c`: Edit while open, Read when locked, removed on reassignment |
| Object and field permissions | What a user can do and see | 9 permission sets in 4 permission set groups with muting |
| Custom permissions | Business-level switches | `Bypass_Automation`, `Can_Correct_Synced_Statement`, `Can_Reopen_Audit`, `Can_Trigger_ERP_Sync` |
| User mode in Apex | Enforces the above in code | Selectors and the console controller; only four classes run `without sharing` |

Details:

- **Public groups:** `North_Managers_Group`, `South_Managers_Group`, `Finance_Group`, `Auditor_Group`, `Legal_Compliance_Group`.
- **Sharing rule example:** SR-13 opens Legal Default cure notices to the legal group.
- **Apex managed sharing** is done by `AuditSharingService`. The share is removed when the auditor is reassigned.

### 7.2 Permissions

| Permission set | Grants |
|---|---|
| PS Core Read | Read access to the core objects, including Outlet Contact Role |
| PS Outlet Management | Create and edit outlets, agreements, zones and outlet contact roles |
| PS Royalty Finance | Statements and waivers |
| PS Audit Execution | Audits, checklist items and cure notices |
| PS Console Access | The Lightning app, tab and the console Apex classes |
| PS ERP Access | Access to the External Credential principal and the ERP classes |
| PS VP Controls | Executive overrides |
| PS Bypass Automation | The `Bypass_Automation` custom permission (admin and data load only) |
| PS_Agent_Access | Access for the Agentforce agent |

**Permission Set Groups (with muting permission sets):** `PSG_VP_Ops`, `PSG_Expansion_Manager`, `PSG_Finance_Controller`, `PSG_Field_Auditor`. Each persona gets one group, and a muting set removes anything the persona should not have.

**Custom permissions:**

| Custom permission | Used by |
|---|---|
| `Bypass_Automation` | `TriggerHandler` bypass |
| `Can_Correct_Synced_Statement` | VR-08, to edit sales after a statement was synced |
| `Can_Reopen_Audit` | VR-12 and VR-13, to edit a locked audit |
| `Can_Trigger_ERP_Sync` | Shows the Sync Invoice action in the console |

**Field-level security** hides the sensitive fields (penalty, waiver and block fields) from roles that do not need them.

### 7.3 Licences

The VP and the South manager use full Salesforce licences. The other personas use Platform licences.

### 7.4 `without sharing` classes (four, each justified)

| Class | Reason |
|---|---|
| `TerritoryCapacityService` | A capacity count and lock must see every outlet in the zone, not only the ones the user can see |
| `ExpansionBlockService` | The block depends on the whole franchisee portfolio, not the caller's slice |
| `AuditSharingService` | It must create and remove share rows for other users |
| `ErrorLogService` | Failures must be logged even for users who cannot see the log object |

All other classes run `with sharing`. Selectors declare their mode in each method: user-mode queries for anything user-facing, and explicit `...System` methods for the internal calls above. `FranchiseOpsConsoleController` queries in user mode.

---

## 8. Declarative automation

### 8.1 Validation rules (15)

| ID | Object | Rule |
|---|---|---|
| VR-01 | Outlet | Activation needs a verified licence, a paid fee and an unexpired licence date |
| VR-02 | Outlet | An outlet cannot reach Territory Approved while the franchisee is Expansion Blocked |
| VR-03 | Outlet | A suspension needs a reason |
| VR-04 | Agreement | The end date must be after the start date |
| VR-05 | Agreement | The MINGUARANTEE plan needs a positive monthly guarantee |
| VR-06 | Statement | The billing month must be the first of a month |
| VR-07 | Statement | Gross sales cannot be negative |
| VR-08 | Statement | Gross sales are protected once synced, unless `Can_Correct_Synced_Statement` |
| VR-09 | Waiver | Justification is mandatory |
| VR-10 | Waiver | The request cannot exceed the royalty plus penalty of the statement |
| VR-11 | Audit | An audit with no checklist items cannot be locked |
| VR-12 | Audit | A locked audit is immutable, unless `Can_Reopen_Audit` |
| VR-13 | Checklist item | Items of a locked audit are immutable, unless `Can_Reopen_Audit` |
| VR-14 | Cure Notice | Resolving a notice needs resolution notes of at least 10 characters |
| VR-15 | Cure Notice | A new notice needs a deadline in the future |

### 8.2 Flows

| ID | Flow | Type | Purpose |
|---|---|---|---|
| FL-01 | `Flow_Statement_BeforeSave` | Record-triggered, before save | Builds or validates `POS_Period_Key__c`, sets `Due_Date__c` from the payment terms in metadata, copies the region |
| FL-02 | `Flow_Audit_BeforeSave` | Record-triggered, before save | Copies the region, defaults status to Scheduled and the date to today |
| FL-03 | `Flow_CureNotice_BeforeSave` | Record-triggered, before save | Copies the region, defaults to Open, sets the deadline to now plus the cure window |
| FL-04 | `Flow_Audit_Locked_AfterSave` | Record-triggered, after save | When an audit becomes Locked: stamp the outlet grade and score, decide pass or fail, create a cure notice on failure, publish `AUDIT_LOCKED` |
| FL-05 | `Flow_CureNotice_AfterSave` | Record-triggered, after save, two scheduled paths | Suspends the outlet on a Critical notice, reinstates it on resolution, warning path (48 hours before deadline), Legal Default path (at deadline) |
| FL-06 | `Flow_Outlet_Application` | Screen flow | Advisory eligibility check and outlet creation |
| FL-07 | `Flow_Daily_License_Expiry` | Scheduled flow, daily 02:00 | Renewal tasks for licences expiring within 60 days |
| FL-09 | `Subflow_Log_System_Error` | Autolaunched subflow | Writes `Error_Integration_Log__c`; called from every fault path |
| FL-10 | `Flow_Get_AtRisk_Outlets_And_Log_Task` | Autolaunched | At-risk outlet triage called by the Agentforce agent |

FL-08 (agreement renewal) was cut for time. The same expiry logic is covered for outlet licences in FL-07.

**Before-save flows** update the triggering record with no extra DML. **Scheduled paths** re-check that the notice is still Open before acting, so a notice resolved in the meantime is left alone.

### 8.3 Approval process: `Waiver_Approval` (on `Royalty_Waiver__c`)

1. **Entry:** `Status__c = Draft` and `Requested_Amount__c > 0`. The submitter is the Regional Expansion Manager.
2. **On submission:** lock the record, set `Pending Approval`, email Finance.
3. **Step 1:** Finance and Royalty Controller reviews every request.
4. **Step 2:** the VP approves only if `Requested_Amount__c > 50000`. Otherwise the waiver is approved after step 1.
5. **Final approval:** status Approved and the requester is notified. The roll-up `Approved_Waiver_Total__c` reduces `Net_Payable__c`. **Final rejection:** status Rejected and the record is unlocked.
6. A requester can never approve their own request. ERP sync is refused while any waiver on the statement is Pending Approval.

The email template `Waiver Decision` is used for notifications.

### 8.4 Notifications

Custom notification types: `Cure_Notice_Warning`, `Cure_Notice_Legal_Default`, `Expansion_Blocked`, `Renewal_Due`.

---

## 9. Apex: classes by layer

There are 47 Apex classes in total. Every production class has a test class.

| Layer | Classes |
|---|---|
| Triggers (5) | `FranchiseOutletTrigger`, `FranchiseAgreementTrigger`, `RoyaltyStatementTrigger`, `StoreAuditTrigger`, `CureNoticeTrigger` (one line each) |
| Framework and handlers | `TriggerHandler` (abstract: bypass and recursion guard), `IBypass`, `FranchiseOutletTriggerHandler`, `FranchiseAgreementTriggerHandler`, `RoyaltyStatementTriggerHandler`, `StoreAuditTriggerHandler`, `CureNoticeTriggerHandler` |
| Selectors | `FranchiseeSelector`, `TerritoryZoneSelector`, `FranchiseOutletSelector`, `FranchiseAgreementSelector`, `RoyaltyStatementSelector`, `StoreAuditSelector`, `CureNoticeSelector` (user-mode methods and explicit `...System` methods) |
| Services | `TerritoryCapacityService`, `ExpansionBlockService`, `RoyaltyCalculatorService`, `AuditSharingService`, `ErrorLogService`, `ComplianceSettings`, `EventPublisher`, `FranchiseConstants` |
| Royalty strategies | `IRoyaltyCalculator`, `RoyaltyStrategyBase`, `FlatRoyaltyStrategy`, `VolumeSlabRoyaltyStrategy`, `MinGuaranteeRoyaltyStrategy` |
| Async and integration | `OverdueRoyaltyBatch`, `OverdueRoyaltyBatchScheduler`, `ErpSyncService`, `ErpInvoiceSyncQueueable`, `ErpSyncFinalizer`, `ErpBillingClient` |
| Invocable (flows and the agent call Apex) | `FranchiseEligibilityInvocable`, `FindFranchiseeAndZoneInvocable`, `OverdueStatementsForFranchiseeInvocable` |
| UI controller | `FranchiseOpsConsoleController` |
| Test support | `TestDataFactory`, `ErpHttpMock` and one test class per production class |

The junction object `Outlet_Contact_Role__c` needs no Apex: it is configured entirely with objects, fields, layouts and permission sets.

---

## 10. Key flows end to end

### 10.1 A new outlet takes a slot

1. A manager moves an outlet to **Territory Approved**.
2. VR-02 checks that the franchisee is not blocked.
3. The before-trigger runs `TerritoryCapacityService`, which locks the zone row, compares capacity and either allows the save or adds an error.
4. The after-trigger recounts `Occupied_Slots__c` and `Total_Active_Outlets__c`.

### 10.2 Month-end royalty

1. A statement is created with gross sales.
2. FL-01 (before save) builds the period key, due date and region.
3. `RoyaltyStatementTriggerHandler` calls `RoyaltyCalculatorService`, which picks the strategy from metadata, calculates the royalty and ad fund, rounds half-up and writes `Calculation_Notes__c`.
4. Roll-ups from approved waivers reduce `Net_Payable__c`.

### 10.3 Overdue statement

1. At 01:00 the scheduler starts `OverdueRoyaltyBatch`.
2. The batch assigns each overdue statement the penalty for its tier.
3. In `finish()`, `ExpansionBlockService` recalculates the block for every touched franchisee. A statement 60 or more days overdue blocks expansion.

### 10.4 Audit to cure notice to escalation

1. The auditor scores checklist items. The roll-ups compute score and critical-fail count.
2. The audit is locked (VR-11 requires at least one item). FL-04 stamps the outlet grade and decides pass or fail against the 70% threshold or any critical fail.
3. On failure FL-04 creates a cure notice, owned by the auditor, and publishes `AUDIT_LOCKED`.
4. On a Critical notice FL-05 suspends the outlet. `ExpansionBlockService` blocks the franchisee through the Apex handler.
5. 48 hours before the deadline the warning path sends a bell notification and an email.
6. At the deadline, if the notice is still Open, the Legal Default path escalates it, notifies the VP and legal group, and SR-13 shares it with legal.
7. Resolving a notice (VR-14 requires notes) reinstates the outlet if no other Critical notice is open.

### 10.5 Waiver

A manager creates the waiver with a justification (VR-09, VR-10). Submit for Approval locks it. Finance reviews it. Above 50,000 the VP also approves. Approval reduces `Net_Payable__c`.

---

## 11. ERP integration (mock)

```
 Org 1 (franchiseops-dev)                                   Org 2 (franchiseops-erp)
 ───────────────────────                                    ────────────────────────
 Console "Sync Invoice" action
   (needs Can_Trigger_ERP_Sync)
        │
 ErpSyncService.enqueue (chunks of 20)
        │
 ErpInvoiceSyncQueueable                                    Salesforce Site
   1. callouts first  ──► ErpBillingClient ──► Named Cred ──►  ErpMockInvoiceApi (Apex REST)
   2. then DML                  ERP_Billing_Mock              │ checks API key (Mock_Setting__c)
   3. then failure handling     (External Credential          │ creates Erp_Mock_Invoice__c
        │                        ERP_Billing_Mock_Cred)       │ returns the SAME invoice for a repeat request
 ErpSyncFinalizer                                             │ outage switch: Force 500
   retries up to 2 times (Compliance_Setting__mdt)
```

- **Named Credential** `ERP_Billing_Mock` with **External Credential** `ERP_Billing_Mock_Cred`. The secret is not stored in the repository. `PS ERP Access` grants the principal.
- **Order of work in the Queueable:** callouts first, then DML, so that "uncommitted work pending" errors cannot happen.
- **Idempotent:** the mock returns the same invoice for a repeated request, so a retry cannot create a duplicate.
- **Retry:** `ErpSyncFinalizer` checks the result and re-enqueues until the retry limit is reached, then marks the statement Failed, logs it and notifies Finance.
- **Outage test:** the Force 500 switch in `Mock_Setting__c` simulates an ERP outage.
- **Guards:** VR-08 protects synced statements, and the sync is refused while a waiver is pending approval.

The mock lives in the `mock-erp` folder and deploys to the second org.

---

## 12. Lightning Web Components

| Component | Role |
|---|---|
| `franchiseOpsConsole` | Parent. Holds state, reactive `@wire` data from `FranchiseOpsConsoleController`, the Sync Invoice action, toast messages and the platform-event subscription |
| `franchiseFilterBar` | Child. Filters (region, status, format) with debounced change events sent to the parent |
| `outletDeepDiveModal` | Child. Detail view of one outlet: agreement, statements, audits and notices |
| shared error utility | One function that turns any Apex or wire error into a readable message |

How it works:

- **Reactive `@wire`.** When the filters change, the wire re-runs with the new parameters.
- **Debouncing** keeps the filter bar from firing a query on each keystroke.
- **Platform-event refresh.** The console subscribes to `Outlet_Compliance_Updated__e` and refreshes through a debounce, so a burst of events causes one reload.
- **User-mode queries** in the controller mean the console never shows a user more than their sharing allows.
- **The Sync Invoice action** is visible only with `Can_Trigger_ERP_Sync`.

---

## 13. Reports and dashboard

**Custom report types:** CRT-01, CRT-02, CRT-03.

| Report | Format | Question it answers |
|---|---|---|
| R-01 | Summary | Billed against outstanding, by region |
| R-02 | Matrix | Audit grades by outlet format |
| R-03 | Joined | Revenue and quality side by side |
| R-04 | Tabular | Blocked franchisees |

**Dashboard:** *Franchise Network Command Center* (5 components), kept in the folders *FranchiseOps Hub Reports* and *FranchiseOps Hub Dashboards*. It runs as the VP.

---

## 14. Agentforce

- **Agent:** `FranchiseOps_Copilot` (employee agent, version 2 active), with a *FranchiseOps Operations* topic alongside the standard Agent Router, General FAQ, Off Topic and Ambiguous Question topics.
- **Action:** FL-10 gives the agent an at-risk outlet triage.
- **Prompt template:** `Draft_Franchisee_Compliance_Notice` (Flex template). It is grounded in record fields, and a person reviews the draft before it is used.
- **Security:** the agent runs with the user's own permissions (`PS_Agent_Access`), so it cannot show a user data they could not already see.

---

## 15. Testing and quality

| Measure | Result |
|---|---|
| Apex tests | 127 run, 100% pass |
| Org-wide coverage | 89% |
| Verification scripts | `verify-p12` to `verify-p18`, zero failures |
| Bulk tests | 200 records per trigger path, for example 200 outlets into 50 free slots give 50 accepted and 150 rejected |

Run the tests:

```powershell
sf apex run test --test-level RunLocalTests --code-coverage --result-format human --wait 40 --target-org franchiseops-dev
```

Run a verification script (anonymous Apex from a file, no Developer Console):

```powershell
sf apex run --file scripts\apex\verify-p18.apex --target-org franchiseops-dev
```

What the tests cover: every service and strategy, the trigger bypass and recursion guard, the capacity lock and bulk limit, sharing rows created and removed, the batch (idempotent re-run), the ERP callout mocks including failure and retry, and negative tests for the validation rules.

Hardening checks: a scan of `without sharing` classes (four, each justified), a check that every selector states its mode, a scan for hard-coded Ids and secrets, and the script `check-selectors.ps1`.

---

## 16. Repository structure

```
franchiseops-hub/
├── force-app/main/default/      # Main org metadata
│   ├── objects/                 # Franchisee fields + 10 custom objects, validation rules
│   ├── customMetadata/          # Royalty plans, slabs, penalty tiers, compliance settings
│   ├── classes/  triggers/      # 47 Apex classes and 5 triggers
│   ├── flows/                   # FL-01..07, FL-09, FL-10 (see section 8)
│   ├── lwc/                     # franchiseOpsConsole, franchiseFilterBar, outletDeepDiveModal
│   ├── permissionsets/  permissionsetgroups/  customPermissions/
│   ├── roles/  groups/  sharingRules/
│   ├── approvalProcesses/  email/  notificationtypes/
│   ├── externalCredentials/  namedCredentials/
│   ├── reports/  dashboards/
│   └── genAiPromptTemplates/  (+ agent metadata)
├── mock-erp/                    # Mock ERP project for the second org
├── manifest/package.xml         # Full deployment manifest
├── scripts/
│   ├── apex/                    # verify-*.apex, schedule-overdue-batch.apex
│   ├── data/                    # seed data for Data Loader, in dependency order
│   ├── reset-demo.ps1
│   ├── check-selectors.ps1
│   └── check-screenshots.ps1
├── docs/                        # ERD, layer, ERP and approval diagrams, test report, deployment notes
└── README.md
```

Tag **`v1.0-final`** marks the first submission state. Tag **`v1.0.1`** adds the `Outlet_Contact_Role__c` junction object.

---

## 17. Setup and deployment (Windows / PowerShell)

### Prerequisites

- Salesforce CLI (`sf`), Git, VS Code with the Salesforce Extension Pack, PowerShell.
- A Developer Edition org with **Einstein and Agentforce enabled** in Setup.

### Clone and log in

```powershell
git clone https://github.com/Srikantmodi/-FranchiseOps-Hub.git franchiseops-hub
cd franchiseops-hub
sf org login web --alias franchiseops-dev
```

### Deploy

The simplest route is the whole manifest:

```powershell
sf project deploy start --manifest manifest\package.xml --target-org franchiseops-dev --test-level RunLocalTests
```

If you prefer staged deployment (recommended when dependencies fail), deploy in this order: objects and metadata types, then roles, groups and permission sets, then Apex, then the UI (LWC, tabs, apps), then flows, then sharing rules, reports and credentials.

### Mock ERP (second org)

```powershell
sf org login web --alias franchiseops-erp
sf project deploy start --source-dir mock-erp --target-org franchiseops-erp
```

Then expose the Apex REST class on a Salesforce Site and put the API key into `Mock_Setting__c`.

### Manual steps (metadata cannot carry these)

| Done | Step |
|---|---|
| [ ] | Create users, assign roles, permission set groups and public groups |
| [ ] | Set the External Credential secret and the Named Credential URL (pointing at the mock ERP Site) |
| [ ] | Schedule the batch: `sf apex run --file scripts\apex\schedule-overdue-batch.apex --target-org franchiseops-dev` |
| [ ] | Confirm the scheduled flow (FL-07) is Active |
| [ ] | Load the seed data from `scripts\data` with Data Loader, in dependency order, using the external IDs |
| [ ] | Create sample Outlet Contact Role rows from the outlet related list |
| [ ] | Set the dashboard running user (VP) |
| [ ] | Agentforce: assign `PS_Agent_Access` and activate `FranchiseOps_Copilot` |

---

## 18. Demo data and demo reset

Demo company: **Zestora Brands** (fictional).

| Item | Count |
|---|---|
| Franchisee groups | 8 |
| Territory zones | 12 (6 North, 6 South) |
| Outlets | 30 (formats: Flagship Store, Express Kiosk, Cloud Kitchen) |
| Agreements | 30 |
| Statements | 3 months |
| Audits | 20 |

Restore the demo state before each run:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\reset-demo.ps1
```

The script uses the `Bypass_Automation` permission so the reload does not fire the business automation.

---

## 19. Known limits

- Synthetic data, a mock ERP (reached through a Salesforce Site and an API key) and sample rates.
- The dashboard runs as a single user (the VP).
- Scheduled jobs run in one time zone.
- Not delivered, to keep scope in check: Jest tests for the LWC, a clean-org deployment proof (`franchiseops-deploy`), the Restriction Rule, FL-08 and two optional reports.

---

## 20. Technology summary

Apex (triggers, handlers, services, selectors, Batch, Queueable, Finalizer, Schedulable, Apex REST, Invocable), SOQL with `FOR UPDATE`, Lightning Web Components, Flow (record-triggered, scheduled, screen, autolaunched), Approval Processes, Validation Rules, Custom Metadata Types, Custom Permissions, Permission Sets and Permission Set Groups with muting, Role Hierarchy, Criteria-Based Sharing Rules, Apex Managed Sharing, Named and External Credentials, Platform Events, Duplicate Management, Master-Detail junction object, Reports and Dashboards, Agentforce (agent, topics, actions, prompt template), Salesforce CLI, Git and GitHub, PowerShell scripts.
