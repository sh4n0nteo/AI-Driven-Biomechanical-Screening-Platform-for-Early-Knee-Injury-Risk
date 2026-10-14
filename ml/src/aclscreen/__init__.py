"""ACL-Screen offline pipeline: pose -> features -> classifier -> SHAP.

Output is agreement with LESS-derived labels ("mocap-rule LESS", D-015; a risk flag), never an
injury outcome. Constants come from aclscreen.config, data paths from aclscreen.paths.
"""
