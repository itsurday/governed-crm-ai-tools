/**
 * Writes the audit row for every AI tool call. This is the only class that runs in system mode:
 * the calling user has no access to AI_Tool_Call__c, yet every call must be logged.
 * It stores a SHA-256 hash of the input, never the raw input.
 */
public without sharing class AiAudit {
    private static final Integer MAX_IDS_LENGTH = 32000;

    public static Id log(
        String tool, String outcome, String reason, List<Id> recordIds,
        Integer rowCount, Long durationMs, String inputJson
    ) {
        AI_Tool_Call__c row = new AI_Tool_Call__c(
            Tool__c = tool,
            Called_By__c = UserInfo.getUserId(),
            Input_Hash__c = hash(inputJson),
            Record_Ids__c = joinIds(recordIds),
            Outcome__c = outcome,
            Denial_Reason__c = reason == null ? null : reason.left(255),
            Row_Count__c = rowCount,
            Duration_Ms__c = durationMs
        );
        Database.insert(row, AccessLevel.SYSTEM_MODE);
        return row.Id;
    }

    @TestVisible
    private static String hash(String inputJson) {
        Blob digest = Crypto.generateDigest('SHA-256', Blob.valueOf(inputJson == null ? '' : inputJson));
        return EncodingUtil.convertToHex(digest);
    }

    private static String joinIds(List<Id> recordIds) {
        if (recordIds == null || recordIds.isEmpty()) {
            return null;
        }
        List<String> parts = new List<String>();
        for (Id i : recordIds) {
            parts.add(String.valueOf(i));
        }
        return String.join(parts, ',').left(MAX_IDS_LENGTH);
    }
}
