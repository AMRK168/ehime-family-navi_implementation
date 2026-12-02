import { useState, useEffect } from 'react';
import {
  Box, Typography, Paper, TextField, Button, Table, TableBody,
  TableCell, TableContainer, TableHead, TableRow, Chip, Snackbar, Alert,
  Tabs, Tab, Dialog, DialogTitle, DialogContent, DialogActions, MenuItem,
  IconButton,
} from '@mui/material';
import DeleteIcon from '@mui/icons-material/Delete';
import PublishIcon from '@mui/icons-material/Publish';
import { dataSource } from '../store/dataSource';
import type { Announcement } from '../types';

interface TabPanelProps {
  children?: React.ReactNode;
  index: number;
  value: number;
}

function TabPanel(props: TabPanelProps) {
  const { children, value, index, ...other } = props;
  return (
    <div role="tabpanel" hidden={value !== index} {...other}>
      {value === index && <Box sx={{ pt: 3 }}>{children}</Box>}
    </div>
  );
}

export default function NotificationPage() {
  const [tabValue, setTabValue] = useState(0);
  const [snack, setSnack] = useState<{ message: string; severity: 'success' | 'error' } | null>(null);

  // ─── お知らせ管理タブ ───
  const [announcements, setAnnouncements] = useState<Announcement[]>([]);
  const [createAnnOpen, setCreateAnnOpen] = useState(false);
  const [annForm, setAnnForm] = useState({ title: '', body: '', category: 'general', published_at: '' });
  const [deleteTarget, setDeleteTarget] = useState<Announcement | null>(null);

  // ─── 通知送信タブ ───
  const [broadcastTitle, setBroadcastTitle] = useState('');
  const [broadcastBody, setBroadcastBody] = useState('');
  const [confirmSendOpen, setConfirmSendOpen] = useState(false);

  const loadAnnouncements = async () => {
    const data = await dataSource.getAnnouncements();
    setAnnouncements(data);
  };

  useEffect(() => {
    loadAnnouncements();
  }, []);

  // ─── お知らせ操作 ───

  const handleCreateAnnouncement = async () => {
    if (!annForm.title.trim() || !annForm.body.trim()) return;
    try {
      await dataSource.createAnnouncement({
        title: annForm.title.trim(),
        body: annForm.body.trim(),
        category: annForm.category,
        published_at: annForm.published_at || undefined,
      });
      setCreateAnnOpen(false);
      setAnnForm({ title: '', body: '', category: 'general', published_at: '' });
      await loadAnnouncements();
      setSnack({ message: 'お知らせを作成しました', severity: 'success' });
    } catch (err) {
      console.error('[NotificationPage] createAnnouncement failed:', err);
      setSnack({ message: 'お知らせの作成に失敗しました', severity: 'error' });
    }
  };

  const handlePublish = async (id: string) => {
    try {
      await dataSource.publishAnnouncement(id);
      await loadAnnouncements();
      setSnack({ message: 'お知らせを公開しました', severity: 'success' });
    } catch (err) {
      console.error('[NotificationPage] publishAnnouncement failed:', err);
      setSnack({ message: '公開に失敗しました', severity: 'error' });
    }
  };

  const handleDeleteAnnouncement = async () => {
    if (!deleteTarget) return;
    try {
      await dataSource.deleteAnnouncement(deleteTarget.announcement_id);
      setDeleteTarget(null);
      await loadAnnouncements();
      setSnack({ message: 'お知らせを削除しました', severity: 'success' });
    } catch (err) {
      console.error('[NotificationPage] deleteAnnouncement failed:', err);
      setSnack({ message: '削除に失敗しました', severity: 'error' });
    }
  };

  // ─── 通知送信操作 ───

  const handleBroadcast = async () => {
    try {
      const result = await dataSource.broadcastNotification(broadcastTitle.trim(), broadcastBody.trim());
      setConfirmSendOpen(false);
      setBroadcastTitle('');
      setBroadcastBody('');
      setSnack({ message: `通知を送信しました（対象デバイス: ${result.target_devices}台）`, severity: 'success' });
    } catch (err) {
      console.error('[NotificationPage] broadcastNotification failed:', err);
      setConfirmSendOpen(false);
      setSnack({ message: '通知の送信に失敗しました', severity: 'error' });
    }
  };

  return (
    <Box>
      <Typography variant="h5" gutterBottom>お知らせ・通知管理</Typography>

      <Tabs value={tabValue} onChange={(_, v) => setTabValue(v)} sx={{ mb: 2 }}>
        <Tab label="お知らせ管理" />
        <Tab label="通知送信" />
      </Tabs>

      {/* ─── お知らせ管理タブ ─── */}
      <TabPanel value={tabValue} index={0}>
        <Box sx={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', mb: 2 }}>
          <Typography variant="h6">お知らせ一覧（{announcements.length}件）</Typography>
          <Button variant="contained" onClick={() => setCreateAnnOpen(true)}>新規作成</Button>
        </Box>

        <TableContainer component={Paper}>
          <Table size="small">
            <TableHead>
              <TableRow>
                <TableCell>タイトル</TableCell>
                <TableCell>カテゴリ</TableCell>
                <TableCell>ステータス</TableCell>
                <TableCell>作成日</TableCell>
                <TableCell>公開日</TableCell>
                <TableCell>操作</TableCell>
              </TableRow>
            </TableHead>
            <TableBody>
              {announcements.map((ann) => (
                <TableRow key={ann.announcement_id}>
                  <TableCell>{ann.title}</TableCell>
                  <TableCell>
                    <Chip
                      label={ann.category}
                      size="small"
                      color={ann.category === 'urgent' ? 'error' : ann.category === 'event' ? 'primary' : 'default'}
                    />
                  </TableCell>
                  <TableCell>
                    <Chip
                      label={ann.is_published ? '公開中' : '下書き'}
                      size="small"
                      color={ann.is_published ? 'success' : 'default'}
                    />
                  </TableCell>
                  <TableCell>{new Date(ann.created_at).toLocaleDateString('ja-JP')}</TableCell>
                  <TableCell>{ann.published_at ? new Date(ann.published_at).toLocaleDateString('ja-JP') : '—'}</TableCell>
                  <TableCell>
                    <IconButton
                      size="small" color="primary"
                      onClick={() => handlePublish(ann.announcement_id)}
                      disabled={ann.is_published}
                      title="公開"
                    >
                      <PublishIcon />
                    </IconButton>
                    <IconButton
                      size="small" color="error"
                      onClick={() => setDeleteTarget(ann)}
                      title="削除"
                    >
                      <DeleteIcon />
                    </IconButton>
                  </TableCell>
                </TableRow>
              ))}
              {announcements.length === 0 && (
                <TableRow>
                  <TableCell colSpan={6} align="center">お知らせはまだありません</TableCell>
                </TableRow>
              )}
            </TableBody>
          </Table>
        </TableContainer>
      </TabPanel>

      {/* ─── 通知送信タブ ─── */}
      <TabPanel value={tabValue} index={1}>
        <Paper sx={{ p: 3 }}>
          <Typography variant="h6" gutterBottom>プッシュ通知一斉送信</Typography>
          <TextField
            fullWidth label="タイトル" value={broadcastTitle}
            onChange={(e) => setBroadcastTitle(e.target.value)} sx={{ mb: 2 }}
          />
          <TextField
            fullWidth label="本文" value={broadcastBody} multiline rows={4}
            onChange={(e) => setBroadcastBody(e.target.value)} sx={{ mb: 2 }}
          />
          <Button
            variant="contained" color="warning"
            onClick={() => setConfirmSendOpen(true)}
            disabled={!broadcastTitle.trim()}
          >
            全ユーザーに送信
          </Button>
        </Paper>
      </TabPanel>

      {/* ─── お知らせ作成ダイアログ ─── */}
      <Dialog open={createAnnOpen} onClose={() => setCreateAnnOpen(false)} maxWidth="sm" fullWidth>
        <DialogTitle>お知らせ新規作成</DialogTitle>
        <DialogContent>
          <TextField
            fullWidth label="タイトル" required margin="dense"
            value={annForm.title}
            onChange={(e) => setAnnForm({ ...annForm, title: e.target.value })}
          />
          <TextField
            fullWidth label="本文" required margin="dense" multiline rows={4}
            value={annForm.body}
            onChange={(e) => setAnnForm({ ...annForm, body: e.target.value })}
          />
          <TextField
            fullWidth select label="カテゴリ" margin="dense"
            value={annForm.category}
            onChange={(e) => setAnnForm({ ...annForm, category: e.target.value })}
          >
            <MenuItem value="general">一般</MenuItem>
            <MenuItem value="event">イベント</MenuItem>
            <MenuItem value="maintenance">メンテナンス</MenuItem>
            <MenuItem value="urgent">緊急</MenuItem>
          </TextField>
          <TextField
            fullWidth label="公開予定日時（任意）" margin="dense" type="datetime-local"
            value={annForm.published_at}
            onChange={(e) => setAnnForm({ ...annForm, published_at: e.target.value })}
            InputLabelProps={{ shrink: true }}
          />
        </DialogContent>
        <DialogActions>
          <Button onClick={() => setCreateAnnOpen(false)}>キャンセル</Button>
          <Button
            variant="contained"
            onClick={handleCreateAnnouncement}
            disabled={!annForm.title.trim() || !annForm.body.trim()}
          >
            作成
          </Button>
        </DialogActions>
      </Dialog>

      {/* ─── お知らせ削除確認ダイアログ ─── */}
      <Dialog open={!!deleteTarget} onClose={() => setDeleteTarget(null)}>
        <DialogTitle>お知らせを削除しますか？</DialogTitle>
        <DialogContent>
          <Typography>「{deleteTarget?.title}」を削除します。この操作は取り消せません。</Typography>
        </DialogContent>
        <DialogActions>
          <Button onClick={() => setDeleteTarget(null)}>キャンセル</Button>
          <Button variant="contained" color="error" onClick={handleDeleteAnnouncement}>削除する</Button>
        </DialogActions>
      </Dialog>

      {/* ─── 通知送信確認ダイアログ ─── */}
      <Dialog open={confirmSendOpen} onClose={() => setConfirmSendOpen(false)}>
        <DialogTitle>通知送信確認</DialogTitle>
        <DialogContent>
          <Typography>全ユーザーに通知を送信します。よろしいですか？</Typography>
          <Paper sx={{ p: 2, mt: 2, bgcolor: 'grey.50' }}>
            <Typography variant="subtitle2">タイトル: {broadcastTitle}</Typography>
            <Typography variant="body2" sx={{ mt: 1 }}>{broadcastBody || '（本文なし）'}</Typography>
          </Paper>
        </DialogContent>
        <DialogActions>
          <Button onClick={() => setConfirmSendOpen(false)}>キャンセル</Button>
          <Button variant="contained" color="warning" onClick={handleBroadcast}>送信する</Button>
        </DialogActions>
      </Dialog>

      <Snackbar open={!!snack} autoHideDuration={3000} onClose={() => setSnack(null)}>
        <Alert severity={snack?.severity || 'success'} onClose={() => setSnack(null)}>{snack?.message}</Alert>
      </Snackbar>
    </Box>
  );
}
