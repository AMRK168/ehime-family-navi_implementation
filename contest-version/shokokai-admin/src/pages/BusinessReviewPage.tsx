import { useState, useEffect } from 'react';
import {
  Box, Typography, Card, CardContent, CardActions, Button, Chip, Grid, Snackbar, Alert,
  Dialog, DialogTitle, DialogContent, DialogActions, TextField, MenuItem,
} from '@mui/material';
import { dataSource } from '../store/dataSource';
import type { BusinessApplication } from '../types';

export default function BusinessReviewPage() {
  const [applications, setApplications] = useState<BusinessApplication[]>([]);
  const [snack, setSnack] = useState<{ message: string; severity: 'success' | 'error' } | null>(null);

  // 新規申請ダイアログ
  const [createOpen, setCreateOpen] = useState(false);
  const [formData, setFormData] = useState({
    business_name: '',
    representative_name: '',
    phone: '',
    email: '',
    address: '',
    business_type: '',
    requested_tier: 'tier1',
    description: '',
  });

  // 却下ダイアログ
  const [rejectOpen, setRejectOpen] = useState(false);
  const [rejectTarget, setRejectTarget] = useState<BusinessApplication | null>(null);
  const [rejectReason, setRejectReason] = useState('');

  const loadApplications = async () => {
    const data = await dataSource.getApplications();
    setApplications(data);
  };

  useEffect(() => {
    loadApplications();
  }, []);

  const handleApprove = async (app: BusinessApplication) => {
    try {
      await dataSource.approveApplication(app.id);
      await loadApplications();
      setSnack({ message: `${app.applicantName} を承認し、事業者として登録しました`, severity: 'success' });
    } catch (err) {
      console.error('[BusinessReviewPage] approveApplication failed:', err);
      setSnack({ message: '承認に失敗しました。ネットワークエラーが発生しました', severity: 'error' });
    }
  };

  const openRejectDialog = (app: BusinessApplication) => {
    setRejectTarget(app);
    setRejectReason('');
    setRejectOpen(true);
  };

  const handleRejectSubmit = async () => {
    if (!rejectTarget || !rejectReason.trim()) return;
    try {
      await dataSource.rejectApplication(rejectTarget.id, rejectReason.trim());
      setRejectOpen(false);
      await loadApplications();
      setSnack({ message: `${rejectTarget.applicantName} の申請を却下しました`, severity: 'success' });
    } catch (err) {
      console.error('[BusinessReviewPage] rejectApplication failed:', err);
      setSnack({ message: '却下に失敗しました。ネットワークエラーが発生しました', severity: 'error' });
    }
  };

  const handleCreateSubmit = async () => {
    if (!formData.business_name.trim() || !formData.representative_name.trim()) return;
    try {
      await dataSource.createApplication({
        business_name: formData.business_name.trim(),
        representative_name: formData.representative_name.trim(),
        phone: formData.phone.trim() || null,
        email: formData.email.trim() || null,
        address: formData.address.trim() || null,
        business_type: formData.business_type.trim() || null,
        requested_tier: formData.requested_tier,
        description: formData.description.trim() || null,
      });
      setCreateOpen(false);
      setFormData({ business_name: '', representative_name: '', phone: '', email: '', address: '', business_type: '', requested_tier: 'tier1', description: '' });
      await loadApplications();
      setSnack({ message: '新規申請を作成しました', severity: 'success' });
    } catch (err) {
      console.error('[BusinessReviewPage] createApplication failed:', err);
      setSnack({ message: '申請の作成に失敗しました', severity: 'error' });
    }
  };

  const pending = applications.filter((a) => a.status === 'pending');
  const processed = applications.filter((a) => a.status !== 'pending');

  return (
    <Box>
      <Box sx={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', mb: 2 }}>
        <Typography variant="h5">事業者申請審査</Typography>
        <Button variant="contained" onClick={() => setCreateOpen(true)}>新規申請（代理登録）</Button>
      </Box>
      <Typography variant="body2" color="text.secondary" sx={{ mb: 3 }}>
        新規事業者からの申請を審査し、ティアを判定して承認/却下します。
        承認すると事業者一覧に自動追加されます。
      </Typography>

      {/* 未審査 */}
      <Typography variant="h6" sx={{ mb: 1 }}>未審査（{pending.length}件）</Typography>
      <Grid container spacing={3} sx={{ mb: 4 }}>
        {pending.map((app) => (
          <Grid item xs={12} md={6} key={app.id}>
            <Card variant="outlined">
              <CardContent>
                <Box sx={{ display: 'flex', justifyContent: 'space-between', mb: 1 }}>
                  <Typography variant="h6">{app.applicantName}</Typography>
                  <Chip label={`希望: ${app.requestedTier}`} size="small" />
                </Box>
                <Typography variant="body2" color="text.secondary">業種: {app.businessType}</Typography>
                <Typography variant="body2" sx={{ mt: 1 }}>{app.description}</Typography>
                <Typography variant="caption" color="text.secondary" sx={{ mt: 1, display: 'block' }}>
                  申請日: {app.appliedAt}
                </Typography>
              </CardContent>
              <CardActions>
                <Button variant="contained" color="success" size="small" onClick={() => handleApprove(app)}>承認</Button>
                <Button variant="outlined" color="error" size="small" onClick={() => openRejectDialog(app)}>却下</Button>
              </CardActions>
            </Card>
          </Grid>
        ))}
        {pending.length === 0 && (
          <Grid item xs={12}>
            <Typography color="text.secondary">現在、未審査の申請はありません。</Typography>
          </Grid>
        )}
      </Grid>

      {/* 処理済み */}
      {processed.length > 0 && (
        <>
          <Typography variant="h6" sx={{ mb: 1 }}>処理済み</Typography>
          <Grid container spacing={2}>
            {processed.map((app) => (
              <Grid item xs={12} md={6} key={app.id}>
                <Card variant="outlined" sx={{ opacity: 0.7 }}>
                  <CardContent>
                    <Box sx={{ display: 'flex', justifyContent: 'space-between' }}>
                      <Typography variant="subtitle1">{app.applicantName}</Typography>
                      <Chip
                        label={app.status === 'approved' ? '承認済み' : '却下'}
                        color={app.status === 'approved' ? 'success' : 'error'}
                        size="small"
                      />
                    </Box>
                  </CardContent>
                </Card>
              </Grid>
            ))}
          </Grid>
        </>
      )}

      {/* 新規申請ダイアログ */}
      <Dialog open={createOpen} onClose={() => setCreateOpen(false)} maxWidth="sm" fullWidth>
        <DialogTitle>新規事業者申請（代理登録）</DialogTitle>
        <DialogContent>
          <TextField
            fullWidth label="事業者名" required margin="dense"
            value={formData.business_name}
            onChange={(e) => setFormData({ ...formData, business_name: e.target.value })}
          />
          <TextField
            fullWidth label="代表者名" required margin="dense"
            value={formData.representative_name}
            onChange={(e) => setFormData({ ...formData, representative_name: e.target.value })}
          />
          <TextField
            fullWidth label="電話番号" margin="dense"
            value={formData.phone}
            onChange={(e) => setFormData({ ...formData, phone: e.target.value })}
          />
          <TextField
            fullWidth label="メールアドレス" margin="dense"
            value={formData.email}
            onChange={(e) => setFormData({ ...formData, email: e.target.value })}
          />
          <TextField
            fullWidth label="住所" margin="dense"
            value={formData.address}
            onChange={(e) => setFormData({ ...formData, address: e.target.value })}
          />
          <TextField
            fullWidth label="業種" margin="dense"
            value={formData.business_type}
            onChange={(e) => setFormData({ ...formData, business_type: e.target.value })}
          />
          <TextField
            fullWidth select label="希望ティア" margin="dense"
            value={formData.requested_tier}
            onChange={(e) => setFormData({ ...formData, requested_tier: e.target.value })}
          >
            <MenuItem value="tier1">Tier 1</MenuItem>
            <MenuItem value="tier2">Tier 2</MenuItem>
            <MenuItem value="tier3">Tier 3</MenuItem>
            <MenuItem value="tier4">Tier 4</MenuItem>
          </TextField>
          <TextField
            fullWidth label="事業概要" margin="dense" multiline rows={3}
            value={formData.description}
            onChange={(e) => setFormData({ ...formData, description: e.target.value })}
          />
        </DialogContent>
        <DialogActions>
          <Button onClick={() => setCreateOpen(false)}>キャンセル</Button>
          <Button
            variant="contained"
            onClick={handleCreateSubmit}
            disabled={!formData.business_name.trim() || !formData.representative_name.trim()}
          >
            申請作成
          </Button>
        </DialogActions>
      </Dialog>

      {/* 却下理由ダイアログ */}
      <Dialog open={rejectOpen} onClose={() => setRejectOpen(false)} maxWidth="sm" fullWidth>
        <DialogTitle>却下理由を入力</DialogTitle>
        <DialogContent>
          <Typography variant="body2" sx={{ mb: 2 }}>
            {rejectTarget?.applicantName} の申請を却下します。理由を入力してください。
          </Typography>
          <TextField
            fullWidth label="却下理由" required multiline rows={3}
            value={rejectReason}
            onChange={(e) => setRejectReason(e.target.value)}
          />
        </DialogContent>
        <DialogActions>
          <Button onClick={() => setRejectOpen(false)}>キャンセル</Button>
          <Button
            variant="contained" color="error"
            onClick={handleRejectSubmit}
            disabled={!rejectReason.trim()}
          >
            却下する
          </Button>
        </DialogActions>
      </Dialog>

      <Snackbar open={!!snack} autoHideDuration={3000} onClose={() => setSnack(null)}>
        <Alert severity={snack?.severity || 'success'} onClose={() => setSnack(null)}>{snack?.message}</Alert>
      </Snackbar>
    </Box>
  );
}
