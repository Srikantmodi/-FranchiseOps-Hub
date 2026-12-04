/**
* TriggerHandler: abstract base class for every trigger in the project (one trigger per
object, no logic in triggers).
* A concrete handler extends it, names itself in handlerName() and overrides only the
contexts it needs.
*
* Bypass: a user holding the custom permission Bypass_Automation, or code calling
TriggerHandler.bypass('Name').
* Recursion guard: onlyUnprocessed() skips a record whose Id and key field values were
already handled in this
* transaction (decision D-44). It is meant for after-save contexts only.
*/
public abstract class TriggerHandler implements IBypass {
public class TriggerHandlerException extends Exception {}
@TestVisible private static Set<String> bypassedHandlers = new Set<String>();
@TestVisible private static Map<String, Set<String>> processedSignatures = new Map<String,
Set<String>>();
/** The handler's own name, used for bypass and for the recursion guard. */
 protected abstract String handlerName();
    /** Called from the trigger body: new MyHandler().run(); */
    public void run() {
        if (!Trigger.isExecuting) {
            throw new TriggerHandlerException('TriggerHandler.run() can only be called from inside a trigger.');
        }
        if (isBypassed()) {
            return;
        }
        switch on Trigger.operationType {
            when BEFORE_INSERT { beforeInsert(); }
            when BEFORE_UPDATE { beforeUpdate(); }
            when AFTER_INSERT { afterInsert(); }
            when AFTER_UPDATE { afterUpdate(); }
            when else { /* delete and undelete are not used in this project */ }
        }
    }
    public Boolean isBypassed() {
        return FeatureManagement.checkPermission(FranchiseConstants.BYPASS_PERMISSION)
            || bypassedHandlers.contains(handlerName());
    }
    public static void bypass(String name) { bypassedHandlers.add(name); }
    public static void clearBypass(String name) { bypassedHandlers.remove(name); }
    public static void clearAllBypasses() { bypassedHandlers.clear(); }
    public static void resetRecursionGuard() { processedSignatures.clear(); }
    /**
     * Returns the Ids of records not yet processed in this transaction in this context.
     * The signature is the record Id plus the values of signatureFields, so a later genuine
change
     * to one of those fields is processed again, while a re-entry with identical values is
skipped.
     */
    protected Set<Id> onlyUnprocessed(List<SObject> records, List<String> signatureFields) {
        String key = handlerName() + '.' + String.valueOf(Trigger.operationType);
        Set<String> seen = processedSignatures.get(key);
        if (seen == null) {
            seen = new Set<String>();
            processedSignatures.put(key, seen);
        }
        Set<Id> fresh = new Set<Id>();
        for (SObject record : records) {
            if (record.Id == null) { continue; }
             String signature = String.valueOf(record.Id);
            for (String fieldName : signatureFields) {
                signature += '|' + String.valueOf(record.get(fieldName));
            }
            if (seen.add(signature)) {
                fresh.add(record.Id);
            }
        }
        return fresh;
    }
    protected virtual void beforeInsert() {}
    protected virtual void beforeUpdate() {}
    protected virtual void afterInsert() {}
    protected virtual void afterUpdate() {}
}