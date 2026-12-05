/**
 * FranchiseConstants: the only place where picklist values and fixed names are spelled out in
 * Apex.
 * Every other class refers to these constants, so a renamed picklist value is a one-line fix.
 */
public with sharing class FranchiseConstants {
    // Franchise_Outlet__c.Status__c
    public static final String OUTLET_SITE_APPLIED = 'Site Applied';
    public static final String OUTLET_TERRITORY_APPROVED = 'Territory Approved';
    public static final String OUTLET_FIT_OUT = 'Fit-Out';
    public static final String OUTLET_ACTIVE = 'Active';
    public static final String OUTLET_SUSPENDED = 'Suspended';
    public static final String OUTLET_TERMINATED = 'Terminated';

    /** BR-01: these four statuses occupy a slot in a Territory Zone. */
    public static final Set<String> SLOT_STATUSES = new Set<String>{
        OUTLET_TERRITORY_APPROVED,
        OUTLET_FIT_OUT,
        OUTLET_ACTIVE,
        OUTLET_SUSPENDED
    };

    // Franchise_Agreement__c.Status__c
    public static final String AGREEMENT_ACTIVE = 'Active';

    // Royalty_Statement__c
    public static final String STATEMENT_DRAFT = 'Draft';
    public static final String STATEMENT_CALCULATED = 'Calculated';
    public static final String ERP_SYNCED = 'Synced';
    public static final String ERP_NOT_SYNCED = 'Not Synced';
    public static final String ERP_QUEUED = 'Queued';
    public static final String ERP_FAILED = 'Failed';
    public static final String STATEMENT_INVOICED = 'Invoiced';
    public static final String WAIVER_PENDING = 'Pending Approval';

    // Cure_Notice__c
    public static final String NOTICE_OPEN = 'Open';

    // Store_Audit__c
    public static final String SEVERITY_CRITICAL = 'Critical';
    public static final String SEVERITY_LEGAL_DEFAULT = 'Legal Default';

    /** BR-04: an open notice with one of these severities blocks expansion. */
    public static final Set<String> BLOCKING_SEVERITIES = new Set<String>{
        SEVERITY_CRITICAL,
        SEVERITY_LEGAL_DEFAULT
    };

    public static final String AUDIT_LOCKED = 'Locked';

    // Outlet_Compliance_Updated__e.Event_Type_c__c
    public static final String EVENT_TERRITORY_CHANGED = 'TERRITORY_CHANGED';
    public static final String EVENT_EXPANSION_BLOCK_CHANGED = 'EXPANSION_BLOCK_CHANGED';
    public static final String EVENT_ROYALTY_SYNCED = 'ROYALTY_SYNCED';

    // Error_Integration_Log__c
    public static final String SOURCE_FLOW = 'Flow';
    public static final String SOURCE_TRIGGER = 'Trigger';
    public static final String SOURCE_BATCH = 'Batch';
    public static final String SOURCE_QUEUEABLE = 'Queueable';
    public static final String SOURCE_INTEGRATION = 'Integration';
    public static final String SOURCE_LWC = 'LWC';
    public static final String LOG_INFO = 'Info';
    public static final String LOG_WARNING = 'Warning';
    public static final String LOG_ERROR = 'Error';

    // Custom permission that switches automation off (held by nobody by default)
    public static final String BYPASS_PERMISSION = 'Bypass_Automation';
}