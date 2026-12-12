import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import listMyPending from '@salesforce/apex/AiProposalService.listMyPending';
import confirmProposal from '@salesforce/apex/AiProposalService.confirm';
import rejectProposal from '@salesforce/apex/AiProposalService.reject';

// Maps the status returned by AiProposalService to a toast variant.
const VARIANTS = {
    Applied: 'success',
    Rejected: 'info',
    Stale: 'warning',
    Expired: 'warning',
    Denied: 'warning',
    NotFound: 'warning',
    Failed: 'error'
};

export default class AiProposalInbox extends LightningElement {
    // Set on record pages; undefined on Home, which lists every pending proposal.
    @api recordId;
    busy = false;
    wiredResult;
    proposals = [];

    // An undefined reactive parameter would stop the wire from running on Home, so send null.
    get targetId() {
        return this.recordId || null;
    }

    @wire(listMyPending, { recordId: '$targetId' })
    wiredProposals(result) {
        this.wiredResult = result;
        this.proposals = result.data || [];
        if (result.error) {
            this.toast('Could not load proposals', this.errorText(result.error), 'error');
        }
    }

    get rows() {
        return this.proposals.map((p) => ({
            id: p.Id,
            type: p.Type__c,
            targetUrl: `/lightning/r/${p.Target_Id__c}/view`,
            targetLabel: p.Target_Id__c,
            field: p.Field__c,
            oldValue: p.Old_Value__c,
            newValue: p.New_Value__c,
            reason: p.Reason__c,
            createdDate: p.CreatedDate,
            expiresAt: p.Expires_At__c
        }));
    }

    get hasRows() {
        return this.proposals.length > 0;
    }

    handleConfirm(event) {
        return this.decide(confirmProposal, event.target.dataset.id);
    }

    handleReject(event) {
        return this.decide(rejectProposal, event.target.dataset.id);
    }

    async decide(action, proposalId) {
        this.busy = true;
        try {
            const res = await action({ proposalId });
            const variant = VARIANTS[res.status] || 'info';
            this.toast(res.status, res.message, variant);
            await refreshApex(this.wiredResult);
        } catch (error) {
            this.toast('Failed', this.errorText(error), 'error');
        } finally {
            this.busy = false;
        }
    }

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    errorText(error) {
        return (error && error.body && error.body.message) || (error && error.message) || 'Unknown error';
    }
}
