/**
* IBypass: anything that can be switched off. TriggerHandler implements it, so tests, data
loads
* and services can turn a handler off without editing the trigger.
*/
public interface IBypass {
Boolean isBypassed();
}