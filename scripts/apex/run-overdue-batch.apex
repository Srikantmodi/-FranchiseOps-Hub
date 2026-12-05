Id jobId = Database.executeBatch(new OverdueRoyaltyBatch(), 200);
System.debug('RESULT batch job id = ' + jobId);
