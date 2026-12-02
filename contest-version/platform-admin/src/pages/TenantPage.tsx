import { useState, useEffect } from 'react';
import {
  Box, Typography, Paper, Table, TableBody, TableCell, TableContainer,
  TableHead, TableRow, Chip, Button, Dialog, DialogTitle, DialogContent,
  DialogActions, TextField, Snackbar, Alert, Grid,
} from '@mui/material';
import { getTenants, addTenant } from '../store/localStorage';
import type { Tenant } from '../types';

const statusMap = {
  active: { label: '稼働中', color: 'success' as const },
  onboarding: { label: '準備中', color: 'info' as const },
  inactive: { label: '未稼働', color: 'default' as const },
};

export default function TenantPage() {
  const [tenants, setTenants] = useState(getTenants());
  const [dialogOpen, setDialogOpen] = useState(false);
  const [newName, setNewName] = useState('');
  const [newRegion, setNewRegion] = useState('');
  const [snack, setSnack] = useState<string | null>(null);

  useEffect(() => { setTenants(getTenants()); }, []);

  const handleAdd = () => {
    if (!newName.trim()) return;
    const tenant: Tenant = {
      id: `tenant_${newName.toLowerCase().replace(/[^a-z]/g, '')}`,
      name: newName.trim(),
      region: newRegion.trim() || '未設定',
      status: 'onboarding',
      mau: 0,
      businesses: 0,
      launchedAt: '',
      monthlyBudgetUsd: 50,
      currentCostUsd: 0,
    };
    addTenant(tenant);
    setTenants(getTenants());
    setDialogOpen(false);
    setNewName('');
    setNewRegion('');
    setSnack(`テナント「${tenant.name}」を追加しました`);
  };

  return (
    <Box>
      <Typography variant="h5" gutterBottom>テナント管理（全国展開）</Typography>
      <Typography variant="body2" color="text.secondary" sx={{ mb: 3 }}>
        マルチテナントSaaSとして各県のエリアを管理。新規テナント追加で全国展開を実現。
      </Typography>

      <Button variant="contained" color="secondary" sx={{ mb: 2 }} onClick={() => setDialogOpen(true)}>
        + 新規テナント追加
      </Button>

      <TableContainer component={Paper}>
        <Table>
          <TableHead>
            <TableRow><TableCell>エリア名</TableCell><TableCell>リージョン</TableCell><TableCell>ステータス</TableCell><TableCell>MAU</TableCell><TableCell>事業者</TableCell><TableCell>予算</TableCell></TableRow>
          </TableHead>
          <TableBody>
            {tenants.map((t) => (
              <TableRow key={t.id}>
                <TableCell>{t.name}</TableCell>
                <TableCell>{t.region}</TableCell>
                <TableCell><Chip label={statusMap[t.status].label} color={statusMap[t.status].color} size="small" /></TableCell>
                <TableCell>{t.mau > 0 ? t.mau.toLocaleString() : '—'}</TableCell>
                <TableCell>{t.businesses > 0 ? `${t.businesses}社` : '—'}</TableCell>
                <TableCell>${t.monthlyBudgetUsd}/月</TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </TableContainer>

      <Dialog open={dialogOpen} onClose={() => setDialogOpen(false)}>
        <DialogTitle>新規テナント追加</DialogTitle>
        <DialogContent>
          <TextField autoFocus fullWidth label="エリア名（例: 高知県）" value={newName} onChange={(e) => setNewName(e.target.value)} sx={{ mt: 1, mb: 2 }} />
          <TextField fullWidth label="リージョン（例: 四国）" value={newRegion} onChange={(e) => setNewRegion(e.target.value)} />
        </DialogContent>
        <DialogActions>
          <Button onClick={() => setDialogOpen(false)}>キャンセル</Button>
          <Button variant="contained" onClick={handleAdd} disabled={!newName.trim()}>追加</Button>
        </DialogActions>
      </Dialog>

      <Snackbar open={!!snack} autoHideDuration={3000} onClose={() => setSnack(null)}>
        <Alert severity="success" onClose={() => setSnack(null)}>{snack}</Alert>
      </Snackbar>

      {/* KPIプレースホルダーセクション */}
      <Paper sx={{ p: 3, mt: 3, opacity: 0.6 }}>
        <Typography variant="h6" gutterBottom color="text.secondary">
          テナント別 KPI（準備中）
        </Typography>
        <Alert severity="info" sx={{ mb: 2 }}>
          実証実験中は ehime テナントのみで運用しています
        </Alert>
        <Grid container spacing={2}>
          {['MAU', 'チェックイン数', '投稿数', 'ユーザー数'].map((label) => (
            <Grid item xs={6} md={3} key={label}>
              <Paper sx={{ p: 2, textAlign: 'center', bgcolor: 'action.disabledBackground' }}>
                <Typography variant="caption" color="text.disabled">{label}</Typography>
                <Typography variant="h5" color="text.disabled">—</Typography>
              </Paper>
            </Grid>
          ))}
        </Grid>
      </Paper>
    </Box>
  );
}
