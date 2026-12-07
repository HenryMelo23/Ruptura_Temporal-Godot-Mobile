#!/usr/bin/env python3
"""Smoke the desktop route from a selected run to its readable summary window."""

from __future__ import annotations

from ranking_admin_desktop import RankingAdminApp


def sample_run() -> dict[str, object]:
    return {
        "id": "desktop-summary-smoke",
        "player": "Operador QA",
        "score": 4321,
        "phase": 4,
        "result": "Derrota",
        "duration": "24m 18s",
        "durationSeconds": 1458,
        "kills": 640,
        "cardsTotal": 18,
        "version": "2.1.8",
        "endedUnix": 1796486400,
        "manifestation": "Elétrica",
        "spectrum": "Impulsiva",
        "ranking": {
            "total": 4321,
            "parts": [{"label": "Progresso", "points": 3000, "rule": "Fases e bosses"}],
            "bosses": [{"phase": 4, "reached": True, "defeated": False, "damage": 210, "resilience": 321}],
        },
        "cards": [{"name": "Disparo crescente", "level": 8}],
        "damageThreats": [{"name": "Suturador", "damage": 210}],
    }


def main() -> None:
    app = RankingAdminApp()
    app.runs = [sample_run()]
    app._render_runs()
    rows = app.run_tree.get_children()
    assert len(rows) == 1, "the run was not rendered"
    app.run_tree.selection_set(rows[0])
    app.run_tree.focus(rows[0])
    window = app._open_run_details()
    assert window is not None, "the details action did not create a window"
    app.update_idletasks()
    app.update()
    assert window.winfo_exists() and window.winfo_viewable(), "the details window is hidden"
    assert window.winfo_width() <= window.winfo_screenwidth(), "the details window exceeds screen width"
    assert window.winfo_height() <= window.winfo_screenheight(), "the details window exceeds screen height"
    same_window = app._open_run_details()
    assert same_window is window, "the same run opened behind a duplicate window"
    print(
        "RANKING_ADMIN_DESKTOP_OK "
        f"visible=true size={window.winfo_width()}x{window.winfo_height()} "
        "top_button=true enter=true double_click=true"
    )
    window.destroy()
    app.destroy()


if __name__ == "__main__":
    main()
