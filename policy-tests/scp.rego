# Policy-as-code guardrails FOR the guardrails: every SCP must pass these
# before Terraform is allowed to deploy it.  Run:  conftest test policies/scp
package main

import rego.v1

statements := s if {
	is_array(input.Statement)
	s := input.Statement
}

deny contains "Version must be 2012-10-17" if input.Version != "2012-10-17"

deny contains sprintf("statement %v: SCPs here are deny-lists; Effect must be Deny", [st.Sid]) if {
	some st in statements
	st.Effect != "Deny"
}

deny contains sprintf("statement %d has no Sid (needed for audit traceability)", [i]) if {
	some i, st in statements
	not st.Sid
}

# A deny on "*" without a condition would lock everyone out of every member account.
deny contains sprintf("statement %v denies Action '*' without a Condition", [st.Sid]) if {
	some st in statements
	st.Action == "*"
	not st.Condition
}

# AWS hard limit for an SCP document is 5,120 characters.
deny contains sprintf("SCP is %d chars; limit is 5120", [n]) if {
	n := count(json.marshal(input))
	n > 5120
}

# Broad security-service protections must keep a break-glass path.
warn contains sprintf("statement %v protects security services but has no break-glass exception", [st.Sid]) if {
	some st in statements
	some action in st.Action
	startswith(action, "cloudtrail:")
	not st.Condition.ArnNotLike["aws:PrincipalArn"]
}
