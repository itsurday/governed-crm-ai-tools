/**
 * Single choke point for AI tools: permission check, on/off switch, field allowlist and row cap.
 * Runs with sharing. Metadata is read in one place so tests can override it.
 */
public with sharing class AiToolGateway {
    public static final String PERMISSION = 'AI_Tools_User';
    private static final Pattern SAFE_FIELD = Pattern.compile('[A-Za-z0-9_]+(\\.[A-Za-z0-9_]+)?');

    /** Tests put tools here to replace the Custom Metadata (for example a disabled tool). */
    @TestVisible
    private static Map<String, AI_Tool__mdt> toolOverride;

    public class Decision {
        public Boolean allowed;
        public String reason;
        public Integer maxRows;
    }

    public static Decision authorize(String toolName) {
        Decision d = new Decision();
        d.allowed = false;
        d.maxRows = 0;
        if (!FeatureManagement.checkPermission(PERMISSION)) {
            d.reason = 'Missing permission ' + PERMISSION;
            return d;
        }
        AI_Tool__mdt tool = tool(toolName);
        if (tool == null) {
            d.reason = 'Unknown tool';
        } else if (tool.Enabled__c != true) {
            d.reason = 'Tool is disabled';
        } else {
            d.allowed = true;
            d.maxRows = tool.Max_Rows__c == null ? 20 : Integer.valueOf(tool.Max_Rows__c);
        }
        return d;
    }

    /** Allowlisted field names for the tool and object. */
    public static List<String> allowedFields(String toolName, String objectName) {
        List<String> fields = new List<String>();
        for (AI_Field_Allowlist__mdt a : allowlistRows(toolName)) {
            if (a.Object__c == objectName && SAFE_FIELD.matcher(a.Field__c).matches()) {
                fields.add(a.Field__c);
            }
        }
        fields.sort();
        return fields;
    }

    /** Returns one map per record that holds only the listed fields. Dotted names read the parent record. */
    public static List<Map<String, Object>> trim(List<SObject> records, List<String> fields) {
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        for (SObject rec : records) {
            Map<String, Object> row = new Map<String, Object>();
            for (String f : fields) {
                row.put(f, read(rec, f));
            }
            rows.add(row);
        }
        return rows;
    }

    private static Object read(SObject rec, String path) {
        List<String> parts = path.split('\\.');
        SObject current = rec;
        for (Integer i = 0; i < parts.size() - 1 && current != null; i++) {
            current = current.getSObject(parts[i]);
        }
        return current == null ? null : current.get(parts[parts.size() - 1]);
    }

    private static AI_Tool__mdt tool(String toolName) {
        if (toolOverride != null && toolOverride.containsKey(toolName)) {
            return toolOverride.get(toolName);
        }
        return deployedTool(toolName);
    }

    private static AI_Tool__mdt deployedTool(String toolName) {
        for (AI_Tool__mdt t : AI_Tool__mdt.getAll().values()) {
            if (t.Tool_Name__c == toolName) {
                return t;
            }
        }
        return null;
    }

    private static List<AI_Field_Allowlist__mdt> allowlistRows(String toolName) {
        AI_Tool__mdt t = deployedTool(toolName); // the allowlist always comes from the deployed records
        List<AI_Field_Allowlist__mdt> rows = new List<AI_Field_Allowlist__mdt>();
        if (t == null) {
            return rows;
        }
        for (AI_Field_Allowlist__mdt a : AI_Field_Allowlist__mdt.getAll().values()) {
            if (a.Tool__c == t.Id) {
                rows.add(a);
            }
        }
        return rows;
    }
}
