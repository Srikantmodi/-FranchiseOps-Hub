import { LightningElement, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { subscribe, unsubscribe, onError } from 'lightning/empApi';
import getConsoleData from '@salesforce/apex/FranchiseOpsConsoleController.getConsoleData';
import OutletDeepDiveModal from 'c/outletDeepDiveModal';
import { reduceErrors } from 'c/errorUtils';

const CHANNEL = '/event/Outlet_Compliance_Updated__e';
const REFRESH_DELAY_MS = 800; // several events in a burst become one refresh

export default class FranchiseOpsConsole extends LightningElement {
    // Model (client side): the filter, the wire result, the selected sort
    filter = { searchTerm: '', region: '', format: '', status: '' };
    data;
    error;
    wiredResult;
    sortedBy = 'code';
    sortedDirection = 'asc';
    subscription;
    isLive = false;
    refreshTimer;

    columns = [
        { label: 'Outlet code', fieldName: 'code', sortable: true },
        { label: 'Outlet', fieldName: 'name', sortable: true },
        { label: 'Franchisee', fieldName: 'franchisee', sortable: true },
        { label: 'Format', fieldName: 'format', sortable: true },
        { label: 'Region', fieldName: 'region', sortable: true },
        { label: 'Status', fieldName: 'status', sortable: true },
        { label: 'Audit grade', fieldName: 'auditGrade', sortable: true },
        { label: 'Outstanding', fieldName: 'outstanding', type: 'currency', sortable: true,
          typeAttributes: { currencyCode: 'INR', maximumFractionDigits: 0 } },
        { type: 'action', typeAttributes: { rowActions: [{ label: 'View', name: 'view' }] } }
    ];

    // Controller: the only place that calls Apex for list data. The wire re-runs when filterJson changes.
    get filterJson() {
        return JSON.stringify(this.filter);
    }

    @wire(getConsoleData, { filterJson: '$filterJson' })
    wiredConsole(result) {
        this.wiredResult = result;
        if (result.data) {
            this.data = result.data;
            this.error = undefined;
        } else if (result.error) {
            this.error = result.error;
            this.data = undefined;
        }
    }

    // View helpers
    get isLoading() {
        return !this.data && !this.error;
    }
    get errorMessages() {
        return this.error ? reduceErrors(this.error) : [];
    }
    get hasRows() {
        return this.data && this.data.rows.length > 0;
    }
    get liveLabel() {
        return this.isLive ? 'Live updates: on' : 'Live updates: off';
    }
    get countLabel() {
        if (!this.data) {
            return '';
        }
        const shown = this.data.rows.length;
        return this.data.truncated
            ? `Showing the first ${this.data.rowLimit} outlets. Narrow the filters to see others.`
            : `${shown} outlet${shown === 1 ? '' : 's'}`;
    }
    get kpiCards() {
        const kpis = this.data ? this.data.kpis : {};
        const card = (key, label, value, isMoney) => ({
            key, label, value, isMoney,
            available: this.data && value !== null && value !== undefined
        });
        return [
            card('outstanding', 'Total outstanding', kpis.totalOutstanding, true),
            card('overdue', 'Overdue statements', kpis.overdueStatements, false),
            card('notices', 'Open cure notices', kpis.openCureNotices, false),
            card('blocked', 'Blocked franchisees', kpis.blockedFranchisees, false)
        ];
    }
    get sortedRows() {
        if (!this.data) {
            return [];
        }
        const key = this.sortedBy;
        const direction = this.sortedDirection === 'asc' ? 1 : -1;
        return [...this.data.rows].sort((a, b) => {
            const left = a[key] === undefined || a[key] === null ? '' : a[key];
            const right = b[key] === undefined || b[key] === null ? '' : b[key];
            if (left < right) { return -1 * direction; }
            if (left > right) { return 1 * direction; }
            return 0;
        });
    }

    // Controller: events from the child and from the table
    handleFilterChange(event) {
        this.filter = { ...event.detail };
    }

    handleSort(event) {
        this.sortedBy = event.detail.fieldName;
        this.sortedDirection = event.detail.sortDirection;
    }

    async handleRowAction(event) {
        if (event.detail.action.name !== 'view') {
            return;
        }
        const result = await OutletDeepDiveModal.open({
            size: 'large',
            label: 'Outlet deep dive',
            description: 'Audits, cure notices and statements for the selected outlet',
            outletId: event.detail.row.outletId
        });
        if (result === 'changed') {
            this.scheduleRefresh();
        }
    }

    // Live refresh: the event carries Ids only, so the component never shows payload data, it simply re-reads (Master 14.4)
    connectedCallback() {
        onError(() => {
            this.isLive = false;
        });
        subscribe(CHANNEL, -1, () => this.scheduleRefresh()).then((response) => {
            this.subscription = response;
            this.isLive = true;
        }).catch(() => {
            this.isLive = false;
        });
    }

    disconnectedCallback() {
        window.clearTimeout(this.refreshTimer);
        if (this.subscription) {
            unsubscribe(this.subscription, () => {});
            this.subscription = undefined;
        }
    }

    scheduleRefresh() {
        window.clearTimeout(this.refreshTimer);
        this.refreshTimer = window.setTimeout(() => {
            if (this.wiredResult) {
                refreshApex(this.wiredResult);
            }
        }, REFRESH_DELAY_MS);
    }
}