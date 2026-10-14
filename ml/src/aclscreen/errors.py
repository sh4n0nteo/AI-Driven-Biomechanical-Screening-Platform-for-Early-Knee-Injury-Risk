"""Pipeline-wide exceptions."""


class DegenerateGeometryError(ValueError):
    """Geometry that has no defined answer (zero-length vector, coincident points).

    Raised instead of returning NaN, so a bad frame or trial fails loudly and gets
    logged to data/manifests/exclusions.csv with a reason code.
    """
