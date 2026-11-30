"""Compatibility exports for the canonical SQL Server connection helpers."""

from database import connect_db, get_db, row_to_dict, rows_to_dicts

__all__ = ["connect_db", "get_db", "row_to_dict", "rows_to_dicts"]
