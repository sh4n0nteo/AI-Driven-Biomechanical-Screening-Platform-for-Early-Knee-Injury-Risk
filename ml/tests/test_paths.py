import pytest

import aclscreen.paths as paths


def test_unset_env_var_fails_loudly(monkeypatch, tmp_path):
    # Point ENV_FILE at a non-existent file so a developer's real ml/.env is not loaded.
    monkeypatch.setattr(paths, "ENV_FILE", tmp_path / "absent.env")
    monkeypatch.delenv(paths.ENV_VAR, raising=False)
    with pytest.raises(paths.DataRootError, match="not set"):
        paths.data_root()
    assert not paths.data_root_available()


def test_missing_folder_fails_loudly(monkeypatch, tmp_path):
    monkeypatch.setattr(paths, "ENV_FILE", tmp_path / "absent.env")
    monkeypatch.setenv(paths.ENV_VAR, str(tmp_path / "does not exist"))
    with pytest.raises(paths.DataRootError, match="not an existing folder"):
        paths.RAW  # noqa: B018 (lazy attribute access is the behaviour under test)


def test_lazy_subdirs_follow_root_with_spaces(monkeypatch, tmp_path):
    root = tmp_path / "Year 3 - Sem 3" / "data"
    root.mkdir(parents=True)
    monkeypatch.setattr(paths, "ENV_FILE", tmp_path / "absent.env")
    monkeypatch.setenv(paths.ENV_VAR, str(root))
    resolved = {name: getattr(paths, name) for name in ("DATA_ROOT", "RAW", "INTERIM", "PROCESSED")}
    assert resolved == {
        "DATA_ROOT": root,
        "RAW": root / "raw",
        "INTERIM": root / "interim",
        "PROCESSED": root / "processed",
    }


def test_env_file_is_read(monkeypatch, tmp_path):
    root = tmp_path / "data"
    root.mkdir()
    env = tmp_path / ".env"
    env.write_text(f"{paths.ENV_VAR}={root}\n")
    monkeypatch.setattr(paths, "ENV_FILE", env)
    monkeypatch.delenv(paths.ENV_VAR, raising=False)
    assert paths.data_root() == root


def test_unknown_attribute_is_an_attribute_error():
    with pytest.raises(AttributeError):
        paths.NOT_A_PATH  # noqa: B018
