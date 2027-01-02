# Changelog

Small improvements, newest first. Changes are made on the `dev` branch and move to `main` after testing in REAPER.

- 2027-01-02: Dialogue scripts saved as CSV or pasted from a spreadsheet are now read correctly when a title or empty rows come before the column names. Before, the column names themselves became lines to record. Excel files already worked.
- 2027-01-01: `HJ_4_SheetToProject` now asks which categories to make when the project was first built with the panel. Before, it always stopped with "No sounds match". It also goes straight to the file chooser when no sheet file is saved in the project.
- 2026-12-31: `HJ_4_SheetToProject` now accepts categories with spaces in their names, such as `Main Boss`. Before, they were split into separate words and the wrong sounds, or none, were picked.
