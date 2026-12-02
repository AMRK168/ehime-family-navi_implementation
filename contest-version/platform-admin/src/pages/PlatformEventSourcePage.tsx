import { useState, useEffect } from 'react';
import {
  Box, Button, Table, TableBody, TableCell, TableContainer, TableHead,
  TableRow, Paper, Chip, Switch, Tooltip, IconButton, Snackbar, Alert,
  CircularProgress, Dialog, DialogTitle, DialogContent, DialogContentText,
  DialogActions, Typography, FormControl, InputLabel, Select, MenuItem,
  Checkbox,
} from '@mui/material';
import { Edit, Delete } from '@mui/icons-material';
import {
  fetchEventSources, fetchTenantList, createEventSource, updateEventSource,
  deleteEventSource, toggleEventSource, triggerValidation, triggerTestScrape,
  overrideEventSource, revalidateEventSource, bulkToggle,
} from '../store/eventSourceApi';
import { getTenantLabel } from '../data/tenantLabels';
import EventSourceDialog from '../components/EventSourceDialog';
import TestScrapeResultDialog from '../components/TestScrapeResultDialog';
import type { EventSource, EventSourceFormData, TestScrapeResult } from '../types/eventSource';

export default function PlatformEventSourcePage() {
  const [sources, setSources] = useState<EventSource[]>([]);
  const [tenants, setTenants] = useState<string[]>([]);
  const [selectedTenant, setSelectedTenant] = useState<string>('all');
  const [selectedIds, setSelectedIds] = useState<Set<string>>(new Set());
  const [dialogOpen, setDialogOpen] = useState(false);
  const [editingSource, setEditingSource] = useState<EventSource | null>(null);
  const [deleteTarget, setDeleteTarget] = useState<EventSource | null>(null);
  const [loadingId, setLoadingId] = useState<string | null>(null);
  const [bulkLoading, setBulkLoading] = useState(false);
  const [scrapeResult, setScrapeResult] = useState<TestScrapeResult | null>(null);
  const [scrapeDialogOpen, setScrapeDialogOpen] = useState(false);
  const [snack, setSnack] = useState<{ message: string; severity: 'success' | 'error' | 'info' } | null>(null);

  useEffect(() => {
    loadTenants();
    loadSources();
  }, []);

  useEffect(() => {
    loadSources();
  }, [selectedTenant]);

  async function loadTenants() {
    try {
      const list = await fetchTenantList();
      setTenants(list);
    } catch (err: any) {
      setSnack({ message: err.message || 'テナント一覧の取得に失敗しました', severity: 'error' });
    }
  }

  async function loadSources() {
    try {
      const tenantId = selectedTenant === 'all' ? undefined : selectedTenant;
      const data = await fetchEventSources(tenantId);
      setSources(data);
    } catch (err: any) {
      setSnack({ message: err.message || 'ソースの取得に失敗しました', severity: 'error' });
    }
  }

  async function handleAdd(data: EventSourceFormData) {
    try {
      await createEventSource(data);
      await loadSources();
      setDialogOpen(false);
      setSnack({ message: 'ソースを追加しました（AI審査待ち）', severity: 'success' });
    } catch (err: any) {
      if (err.status === 409) {
        setSnack({ message: 'このURLは既に登録されています', severity: 'error' });
      } else {
        setSnack({ message: err.message || 'エラーが発生しました', severity: 'error' });
      }
      throw err;
    }
  }

  async function handleEdit(data: EventSourceFormData) {
    if (!editingSource) return;
    try {
      await updateEventSource(editingSource.source_id, data);
      await loadSources();
      setDialogOpen(false);
      setEditingSource(null);
      setSnack({ message: 'ソースを更新しました', severity: 'success' });
    } catch (err: any) {
      if (err.status === 409) {
        setSnack({ message: 'このURLは既に登録されています', severity: 'error' });
      } else {
        setSnack({ message: err.message || 'エラーが発生しました', severity: 'error' });
      }
      throw err;
    }
  }

  async function handleDelete() {
    if (!deleteTarget) return;
    try {
      await deleteEventSource(deleteTarget.source_id);
      await loadSources();
      setDeleteTarget(null);
      setSnack({ message: 'ソースを削除しました', severity: 'success' });
    } catch (err: any) {
      setSnack({ message: err.message || '削除に失敗しました', severity: 'error' });
    }
  }

  async function handleToggle(source: EventSource) {
    try {
      await toggleEventSource(source.source_id);
      await loadSources();
    } catch (err: any) {
      setSnack({ message: err.message || '切り替えに失敗しました', severity: 'error' });
    }
  }

  async function handleValidate(id: string) {
    setLoadingId(id);
    try {
      const result = await triggerValidation(id);
      await loadSources();
      if (result.decision === 'APPROVED') {
        setSnack({ message: 'AI審査通過: 有効化されました', severity: 'success' });
      } else {
        setSnack({ message: `AI審査不合格: ${result.reason}`, severity: 'error' });
      }
    } catch (err: any) {
      setSnack({ message: `判定に失敗しました: ${err.message}。再試行してください`, severity: 'error' });
    } finally {
      setLoadingId(null);
    }
  }

  async function handleTestScrape(id: string) {
    setLoadingId(id);
    try {
      const result = await triggerTestScrape(id);
      setScrapeResult(result);
      setScrapeDialogOpen(true);
    } catch (err: any) {
      setSnack({ message: err.message || 'テストスクレイプに失敗しました', severity: 'error' });
    } finally {
      setLoadingId(null);
    }
  }

  async function handleOverride(source: EventSource) {
    const confirmed = window.confirm(
      'AI判定を上書きし、このソースを強制的にアクティブ状態にします。この操作は監査ログに記録されます。よろしいですか？'
    );
    if (!confirmed) return;

    setLoadingId(source.source_id);
    try {
      await overrideEventSource(source.source_id);
      await loadSources();
      setSnack({ message: 'オーバーライドしました。ソースがアクティブになりました。', severity: 'success' });
    } catch (err: any) {
      setSnack({ message: err.message || 'オーバーライドに失敗しました', severity: 'error' });
    } finally {
      setLoadingId(null);
    }
  }

  async function handleRevalidate(source: EventSource) {
    setLoadingId(source.source_id);
    try {
      const result = await revalidateEventSource(source.source_id);
      await loadSources();
      if (result.decision === 'APPROVED') {
        setSnack({ message: '再判定通過: 有効化されました', severity: 'success' });
      } else {
        setSnack({ message: `再判定不合格: ${result.reason}`, severity: 'error' });
      }
    } catch (err: any) {
      setSnack({ message: `再判定に失敗しました: ${err.message}`, severity: 'error' });
    } finally {
      setLoadingId(null);
    }
  }

  async function handleBulkToggle(isActive: boolean) {
    const ids = [...selectedIds];
    setBulkLoading(true);
    try {
      const result = await bulkToggle(ids, isActive);
      setSelectedIds(new Set());
      await loadSources();
      const action = isActive ? '有効化' : '無効化';
      setSnack({
        message: `一括${action}: ${result.updated}件更新, ${result.skipped}件スキップ`,
        severity: 'success',
      });
    } catch (err: any) {
      setSnack({ message: err.message || '一括操作に失敗しました', severity: 'error' });
    } finally {
      setBulkLoading(false);
    }
  }

  function handleSelectAll(checked: boolean) {
    if (checked) {
      setSelectedIds(new Set(sources.map((s) => s.source_id)));
    } else {
      setSelectedIds(new Set());
    }
  }

  function handleSelectOne(sourceId: string, checked: boolean) {
    const next = new Set(selectedIds);
    if (checked) {
      next.add(sourceId);
    } else {
      next.delete(sourceId);
    }
    setSelectedIds(next);
  }

  function truncateUrl(url: string, maxLen = 40): string {
    return url.length > maxLen ? url.slice(0, maxLen) + '…' : url;
  }

  function renderStatusChip(source: EventSource) {
    switch (source.status) {
      case 'pending':
        return <Chip label="審査待ち" color="warning" size="small" />;
      case 'active':
        return <Chip label="承認済み" color="success" size="small" />;
      case 'rejected':
        return (
          <Tooltip title={source.rejection_reason || ''}>
            <Chip label="拒否" color="error" size="small" />
          </Tooltip>
        );
      default:
        return null;
    }
  }

  function renderLastStatus(source: EventSource) {
    if (!source.last_status) return '—';
    if (source.last_status === 'error') {
      return (
        <Tooltip title={source.error_message || ''}>
          <Chip label="エラー" color="error" size="small" variant="outlined" />
        </Tooltip>
      );
    }
    return source.last_status;
  }

  const allSelected = sources.length > 0 && selectedIds.size === sources.length;

  return (
    <Box>
      <Box sx={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', mb: 3 }}>
        <Typography variant="h5">イベントソース管理</Typography>
        <Button variant="contained" onClick={() => { setEditingSource(null); setDialogOpen(true); }}>
          ソース追加
        </Button>
      </Box>

      {/* Tenant Filter */}
      <Box sx={{ mb: 2 }}>
        <FormControl size="small" sx={{ minWidth: 200 }}>
          <InputLabel>テナントフィルタ</InputLabel>
          <Select
            value={selectedTenant}
            label="テナントフィルタ"
            onChange={(e) => setSelectedTenant(e.target.value)}
          >
            <MenuItem value="all">全テナント</MenuItem>
            {tenants.map((tid) => (
              <MenuItem key={tid} value={tid}>
                {getTenantLabel(tid)}
              </MenuItem>
            ))}
          </Select>
        </FormControl>
      </Box>

      {/* Bulk Action Toolbar */}
      {selectedIds.size > 0 && (
        <Box sx={{ display: 'flex', alignItems: 'center', gap: 2, mb: 2, p: 1.5, bgcolor: 'action.selected', borderRadius: 1 }}>
          <Typography variant="body2">
            {selectedIds.size}件選択中
          </Typography>
          <Button
            variant="contained"
            color="success"
            size="small"
            onClick={() => handleBulkToggle(true)}
            disabled={bulkLoading}
            startIcon={bulkLoading ? <CircularProgress size={14} /> : undefined}
          >
            一括有効化
          </Button>
          <Button
            variant="contained"
            color="warning"
            size="small"
            onClick={() => handleBulkToggle(false)}
            disabled={bulkLoading}
            startIcon={bulkLoading ? <CircularProgress size={14} /> : undefined}
          >
            一括無効化
          </Button>
        </Box>
      )}

      <TableContainer component={Paper}>
        <Table size="small">
          <TableHead>
            <TableRow>
              <TableCell padding="checkbox">
                <Checkbox
                  checked={allSelected}
                  indeterminate={selectedIds.size > 0 && !allSelected}
                  onChange={(e) => handleSelectAll(e.target.checked)}
                />
              </TableCell>
              <TableCell>テナント</TableCell>
              <TableCell>名前</TableCell>
              <TableCell>URL</TableCell>
              <TableCell>種別</TableCell>
              <TableCell>ステータス</TableCell>
              <TableCell>有効</TableCell>
              <TableCell>登録者</TableCell>
              <TableCell>審査日時</TableCell>
              <TableCell>最終取得</TableCell>
              <TableCell>最終結果</TableCell>
              <TableCell>操作</TableCell>
            </TableRow>
          </TableHead>
          <TableBody>
            {sources.map((source) => (
              <TableRow
                key={source.source_id}
                sx={{ opacity: source.is_active ? 1 : 0.5 }}
                selected={selectedIds.has(source.source_id)}
              >
                <TableCell padding="checkbox">
                  <Checkbox
                    checked={selectedIds.has(source.source_id)}
                    onChange={(e) => handleSelectOne(source.source_id, e.target.checked)}
                  />
                </TableCell>
                <TableCell>{getTenantLabel(source.tenant_id)}</TableCell>
                <TableCell>{source.name}</TableCell>
                <TableCell>
                  <Tooltip title={source.url}>
                    <span>{truncateUrl(source.url)}</span>
                  </Tooltip>
                </TableCell>
                <TableCell>
                  {source.source_type === 'html_link_list' ? 'リンク一覧' : 'HTMLスクレイプ'}
                </TableCell>
                <TableCell>{renderStatusChip(source)}</TableCell>
                <TableCell>
                  {source.status === 'active' ? (
                    <Switch
                      checked={source.is_active}
                      onChange={() => handleToggle(source)}
                      size="small"
                    />
                  ) : (
                    <Tooltip title="AI審査完了後に有効化できます">
                      <span>
                        <Switch checked={source.is_active} disabled size="small" />
                      </span>
                    </Tooltip>
                  )}
                </TableCell>
                <TableCell>{source.created_by || '—'}</TableCell>
                <TableCell>
                  {source.reviewed_at
                    ? new Date(source.reviewed_at).toLocaleString('ja-JP')
                    : '未審査'}
                </TableCell>
                <TableCell>
                  {source.last_scraped_at
                    ? new Date(source.last_scraped_at).toLocaleString('ja-JP')
                    : '—'}
                </TableCell>
                <TableCell>{renderLastStatus(source)}</TableCell>
                <TableCell>
                  {loadingId === source.source_id ? (
                    <CircularProgress size={24} />
                  ) : (
                    <Box sx={{ display: 'flex', gap: 0.5, alignItems: 'center', flexWrap: 'wrap' }}>
                      <IconButton
                        size="small"
                        title="編集"
                        onClick={() => { setEditingSource(source); setDialogOpen(true); }}
                      >
                        <Edit fontSize="small" />
                      </IconButton>
                      <IconButton
                        size="small"
                        title="削除"
                        onClick={() => setDeleteTarget(source)}
                      >
                        <Delete fontSize="small" />
                      </IconButton>
                      {source.status === 'pending' && (
                        <Button
                          variant="outlined"
                          size="small"
                          onClick={() => handleValidate(source.source_id)}
                        >
                          今すぐ判定
                        </Button>
                      )}
                      {source.status === 'active' && (
                        <Button
                          variant="outlined"
                          size="small"
                          onClick={() => handleTestScrape(source.source_id)}
                        >
                          テストスクレイプ
                        </Button>
                      )}
                      {source.status === 'rejected' && (
                        <>
                          <Button
                            variant="outlined"
                            size="small"
                            color="warning"
                            onClick={() => handleOverride(source)}
                          >
                            オーバーライド
                          </Button>
                          <Button
                            variant="outlined"
                            size="small"
                            onClick={() => handleRevalidate(source)}
                          >
                            再判定
                          </Button>
                        </>
                      )}
                    </Box>
                  )}
                </TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </TableContainer>

      {/* Add/Edit Dialog */}
      <EventSourceDialog
        open={dialogOpen}
        source={editingSource}
        onClose={() => { setDialogOpen(false); setEditingSource(null); }}
        onSubmit={editingSource ? handleEdit : handleAdd}
      />

      {/* Test Scrape Result Dialog */}
      <TestScrapeResultDialog
        open={scrapeDialogOpen}
        result={scrapeResult}
        onClose={() => { setScrapeDialogOpen(false); setScrapeResult(null); }}
      />

      {/* Delete Confirmation Dialog */}
      <Dialog open={!!deleteTarget} onClose={() => setDeleteTarget(null)}>
        <DialogTitle>削除確認</DialogTitle>
        <DialogContent>
          <DialogContentText>
            「{deleteTarget?.name}」({deleteTarget?.url})を削除しますか？
          </DialogContentText>
        </DialogContent>
        <DialogActions>
          <Button onClick={() => setDeleteTarget(null)}>キャンセル</Button>
          <Button onClick={handleDelete} color="error" variant="contained">削除</Button>
        </DialogActions>
      </Dialog>

      {/* Snackbar */}
      <Snackbar
        open={!!snack}
        autoHideDuration={4000}
        onClose={() => setSnack(null)}
      >
        <Alert severity={snack?.severity || 'info'} onClose={() => setSnack(null)}>
          {snack?.message}
        </Alert>
      </Snackbar>
    </Box>
  );
}
