@IsTest
private class TriggerHandlerTest {
    /** Smallest possible concrete handler. It proves the abstract class can be extended. */
    private class DemoHandler extends TriggerHandler {
        protected override String handlerName() { return 'DemoHandler'; }
        public Set<Id> filter(List<SObject> records) {
            return onlyUnprocessed(records, new List<String>{ 'Name' });
        }
    }
    @IsTest
    static void runOutsideATriggerThrows() {
        Boolean thrown = false;
        try {
            new DemoHandler().run();
        } catch (TriggerHandler.TriggerHandlerException e) {
            thrown = true;
        }
        System.assert(thrown, 'run() must refuse to run outside a trigger');
    }
    @IsTest
    static void bypassCanBeSwitchedOnAndOff() {
        TriggerHandler.clearAllBypasses();
        DemoHandler handler = new DemoHandler();
        System.assertEquals(false, handler.isBypassed(), 'not bypassed by default');
        TriggerHandler.bypass('DemoHandler');
         System.assertEquals(true, handler.isBypassed(), 'bypassed after bypass()');
        TriggerHandler.clearBypass('DemoHandler');
        System.assertEquals(false, handler.isBypassed(), 'normal again after clearBypass()');
        TriggerHandler.bypass('DemoHandler');
        TriggerHandler.clearAllBypasses();
        System.assertEquals(false, handler.isBypassed(), 'clearAllBypasses() removes everything');
    }
    @IsTest
    static void interfaceIsImplemented() {
        IBypass asInterface = new DemoHandler();
        System.assertEquals(false, asInterface.isBypassed());
    }
    @IsTest
    static void recursionGuardSkipsIdenticalReentryButNotRealChanges() {
        TriggerHandler.resetRecursionGuard();
        Account a1 = TestDataFactory.franchisee('TH-001', 'South', true);
        Account a2 = TestDataFactory.franchisee('TH-002', 'North', true);
        List<Account> records = new List<Account>{ a1, a2 };
        DemoHandler handler = new DemoHandler();
        System.assertEquals(2, handler.filter(records).size(), 'first pass processes both');
        System.assertEquals(0, handler.filter(records).size(), 'identical re-entry is skipped');
        a1.Name = 'Changed name';
        Set<Id> third = handler.filter(records);
        System.assertEquals(1, third.size(), 'a genuine change is processed again');
        System.assert(third.contains(a1.Id));
        TriggerHandler.resetRecursionGuard();
        System.assertEquals(2, handler.filter(records).size(), 'after reset both are processed');
    }
}