# Unit tests for the SCP policy itself:  conftest verify -p policy-tests
package main

import rego.v1

test_allow_statement_rejected if {
	deny["statement AllowAll: SCPs here are deny-lists; Effect must be Deny"] with input as {
		"Version": "2012-10-17",
		"Statement": [{"Sid": "AllowAll", "Effect": "Allow", "Action": "*", "Resource": "*"}],
	}
}

test_unconditional_deny_star_rejected if {
	deny["statement Lockout denies Action '*' without a Condition"] with input as {
		"Version": "2012-10-17",
		"Statement": [{"Sid": "Lockout", "Effect": "Deny", "Action": "*", "Resource": "*"}],
	}
}

test_missing_breakglass_warns if {
	count(warn) == 1 with input as {
		"Version": "2012-10-17",
		"Statement": [{"Sid": "NoBG", "Effect": "Deny", "Action": ["cloudtrail:StopLogging"], "Resource": "*"}],
	}
}

test_good_scp_passes if {
	count(deny) == 0 with input as {
		"Version": "2012-10-17",
		"Statement": [{
			"Sid": "Ok", "Effect": "Deny", "Action": "ec2:RunInstances", "Resource": "*",
			"Condition": {"StringNotEquals": {"aws:RequestedRegion": ["us-east-1"]}},
		}],
	}
}
