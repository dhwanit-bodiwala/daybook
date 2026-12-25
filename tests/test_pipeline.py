from pipeline.ingest import compute_file_hash, resolve_container_path, verify_batch
import pytest

def test_compute_file_hash_same_content_is_deterministic(tmp_path):

    sample = tmp_path / 'sample.csv'
    sample.write_text('a,b,c\n1,2,3\n', encoding='utf-8')

    t1 = compute_file_hash(file_path=sample)
    t2 = compute_file_hash(file_path=sample)

    assert (t1 == t2) 
    assert (len(t1) == 64)

def test_compute_file_hash_changes_when_content_changes(tmp_path):

    sample1 =  tmp_path / 's1.txt'
    sample2 = tmp_path / 's2.txt'

    sample1.write_text('Hello good morning',encoding='UTF-8')
    sample2.write_text('hello good morning!',encoding='UTF-8')

    t1 = compute_file_hash(file_path=sample1)
    t2 = compute_file_hash(file_path=sample2)

    assert t1 != t2


def test_resolve_container_path_batches(tmp_path):

    sample = tmp_path / "batches" / "sales.csv"

    t1 = resolve_container_path(sample)

    assert t1 == '/var/opt/mssql/batches/sales.csv'


def test_resolve_container_path_raw(tmp_path):

    sample = tmp_path / "raw" / "online_retail.csv"

    t1 = resolve_container_path(sample)

    assert t1 == '/var/opt/mssql/import/online_retail.csv'


def test_resolve_container_path_rejects_single_quote(tmp_path):

    sample = tmp_path / "batches" / "bad'file.csv"

    with pytest.raises(ValueError,match="single quote"):

        resolve_container_path(sample)



def test_resolve_container_path_rejects_unknown_folder(tmp_path):

    sample = tmp_path / "downloads" / "sales.csv"

    with pytest.raises(ValueError,match="Unsupported folder"):

        resolve_container_path(sample)


class FakeCursor:
    def __init__(self, row):
        self._row = row

    def execute(self, sql, params=None):
        pass

    def fetchone(self):
        return self._row


class FakeConn:
    def __init__(self, row):
        self._row = row

    def cursor(self):
        return FakeCursor(self._row)


def test_verify_batch_passes_when_reconciled():
    expected = (1, "completed", 100, 70, 10, 20)
    conn = FakeConn(expected)

    assert verify_batch(conn, 1) == expected


def test_verify_batch_raises_when_batch_missing():
    conn = FakeConn(None)

    with pytest.raises(RuntimeError):
        verify_batch(conn, 99)


def test_verify_batch_raises_when_status_not_completed():
    conn = FakeConn((1, "failed", 100, 70, 10, 20))

    with pytest.raises(RuntimeError):
        verify_batch(conn, 1)


def test_verify_batch_raises_on_row_count_mismatch():
    conn = FakeConn((1, "completed", 100, 70, 10, 15))

    with pytest.raises(RuntimeError):
        verify_batch(conn, 1)