import LightningModal from 'lightning/modal';
import { api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import hasSyncPermission from '@salesforce/customPermission/Can_Trigger_ERP_Sync';
import getOutletDetail from '@salesforce/apex/FranchiseOpsConsoleController.getOutletDetail';
import syncInvoice from '@salesforce/apex/FranchiseOpsConsoleController.syncInvoice';
import recheckEligibility from '@salesforce/apex/FranchiseOpsConsoleController.recheckEligibility';
import { reduceErrors } from 'c/errorUtils';

const SYNC_ACTIONS = [{ label: 'Sync invoice to ERP', name: 'sync' }];
const NO_ACTIONS = [{ label: 'Sync not available', name: 'none', disabled: true }];

export default class OutletDeepDiveModal extends LightningModal {
    @api outletId;

    detail;
    error;
    wiredResult;
    isBusy = false;
    changed = false;
    eligibility;

    auditColumns = [
        { label: 'Audit', fieldName: 'reference' },
        { label: 'Date', fieldName: 'auditDate', type: 'date-local' },
        { label: 'Status', fieldName: 'status' },
        { label: 'Grade', fieldName: 'grade' },
        { label: 'Score', fieldName: 'scorePct', type: 'number', typeAttributes: { maximumFractionDigits: 0 } },
        { label: 'Pass', fieldName: 'passCount', type: 'number' },
        { label: 'Partial', fieldName: 'partialCount', type: 'number' },
        { label: 'Fail', fieldName: 'failCount', type: 'number' }
    ];
    noticeColumns = [
        { label: 'Reason', fieldName: 'reason' },
        { label: 'Severity', fieldName: 'severity' },
        { label: 'Status', fieldName: 'status' },
        { label: 'Fix deadline', fieldName: 'deadline', type: 'date',
          typeAttributes: { year: 'numeric', month: 'short', day: '2-digit', hour: '2-digit', minute: '2-digit' } }
    ];
    statementColumns = [
        { label: 'Statement', fieldName: 'periodKey' },
        { label: 'Month', fieldName: 'billingMonth', type: 'date-local', typeAttributes: { year: 'numeric', month: 'short' } },
        { label: 'Net payable', fieldName: 'netPayable', type: 'currency', typeAttributes: { currencyCode: 'INR' } },
        { label: 'Outstanding', fieldName: 'outstanding', type: 'currency', typeAttributes: { currencyCode: 'INR' } },
        { label: 'Days overdue', fieldName: 'daysOverdue', type: 'number' },
        { label: 'Status', fieldName: 'status' },
        { label: 'ERP', fieldName: 'erpStatus' },
        { label: 'Invoice', fieldName: 'invoiceNumber' },
        { type: 'action', typeAttributes: { rowActions: this.getRowActions.bind(this) } }
    ];

    // Model: the wire result held by this component
    @wire(getOutletDetail, { outletId: '$outletId' })
    wiredDetail(result) {
        this.wiredResult = result;
        if (result.data) {
            this.detail = result.data;
            this.error = undefined;
        } else if (result.error) {
            this.error = result.error;
            this.detail = undefined;
        }
    }

    get headerLabel() {
        return this.detail ? `${this.detail.code}: ${this.detail.name}` : 'Outlet deep dive';
    }
    get isLoading() {
        return !this.detail && !this.error;
    }
    get showSpinner() {
        return this.isBusy || this.isLoading;
    }
    get errorMessages() {
        return this.error ? reduceErrors(this.error) : [];
    }
    get hasAudits() {
        return this.detail && this.detail.audits.length > 0;
    }
    get hasNotices() {
        return this.detail && this.detail.notices.length > 0;
    }
    get hasStatements() {
        return this.detail && this.detail.statements.length > 0;
    }
    // the button is hidden in the browser; the Apex method checks the same permission again (D-69)
    get statementRows() {
        return this.detail.statements.map((row) => ({ ...row, canSyncRow: hasSyncPermission && row.syncable }));
    }
    get eligibilityMessage() {
        return this.eligibility ? this.eligibility.message : undefined;
    }
    get eligibilityClass() {
        const tone = this.eligibility && this.eligibility.isEligible ? 'slds-theme_success' : 'slds-theme_warning';
        return `slds-box slds-box_x-small slds-m-bottom_small ${tone}`;
    }

    getRowActions(row, doneCallback) {
        doneCallback(row.canSyncRow ? SYNC_ACTIONS : NO_ACTIONS);
    }

    // Controller: user intent becomes an imperative Apex call, then a toast
    async handleStatementAction(event) {
        if (event.detail.action.name !== 'sync') {
            return;
        }
        this.isBusy = true;
        try {
            const result = await syncInvoice({ statementId: event.detail.row.id });
            this.changed = true;
            this.toast('Invoice sync', result.message, 'success');
            // the queueable finishes a few seconds later: re-read twice so the new status appears
            window.setTimeout(() => refreshApex(this.wiredResult), 4000);
            window.setTimeout(() => refreshApex(this.wiredResult), 9000);
        } catch (error) {
            this.toast('Sync failed', reduceErrors(error).join(' '), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleRecheck() {
        this.isBusy = true;
        try {
            this.eligibility = await recheckEligibility({ outletId: this.outletId });
            this.toast('Eligibility rechecked', this.eligibility.isEligible ? 'Eligible' : 'Not eligible', this.eligibility.isEligible ? 'success' : 'warning');
        } catch (error) {
            this.toast('Recheck failed', reduceErrors(error).join(' '), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    handleClose() {
        this.close(this.changed ? 'changed' : 'closed');
    }

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}