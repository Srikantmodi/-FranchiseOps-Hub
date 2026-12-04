Franchise_Outlet__c outlet = [SELECT Id FROM Franchise_Outlet__c WHERE Outlet_Code__c = 'BLR002'];
Royalty_Statement__c st = new Royalty_Statement__c(
    Outlet__c = outlet.Id,
    Billing_Month__c = Date.newInstance(2026, 8, 1),
    POS_Period_Key__c = 'BLR002-202608',
    Gross_Sales__c = 1200000,
    Royalty_Plan_Type__c = 'SLAB',
    Calculated_Royalty__c = 63000,
    Ad_Fund_Fee__c = 24000,
    Late_Penalty__c = 0,
    Amount_Paid__c = 87000,
    Status__c = 'Paid',
    ERP_Sync_Status__c = 'Not Synced'
);
insert st;
Royalty_Statement__c saved = [SELECT POS_Period_Key__c, Region__c, Due_Date__c, Net_Payable__c, Outstanding__c FROM Royalty_Statement__c WHERE Id = :st.Id];
System.debug('RESULT statement ' + saved.POS_Period_Key__c + ' region=' + saved.Region__c + ' due=' + saved.Due_Date__c + ' net=' + saved.Net_Payable__c + ' outstanding=' + saved.Outstanding__c);