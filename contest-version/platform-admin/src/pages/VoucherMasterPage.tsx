import { useState, useEffect } from 'react';
import {
  Box, Typography, Paper, Table, TableBody, TableCell, TableContainer,
  TableHead, TableRow, Chip, Switch, Grid, TextField, Button, Snackbar, Alert,
} from '@mui/material';
import { getVoucherPresets, toggleVoucherPreset, getVoucherRules, saveVoucherRules } from '../store/localStorage';
import type { VoucherRules } from '../types';

export default function VoucherMasterPage() {
  const [presets, setPresets] = useState(getVoucherPresets());
  const [rules, setRules] = useState<VoucherRules>(getVoucherRules());
  const [snack, setSnack] = useState<string | null>(null);

  useEffect(() => {
    setPresets(getVoucherPresets());
    setRules(getVoucherRules());
  }, []);

  const handleTogglePreset = (presetId: string, name: string, active: boolean) => {
    toggleVoucherPreset(presetId);
    setPresets(getVoucherPresets());
    setSnack(`${name} を${!active ? '有効' : '無効'}にしました`);
  };

  const handleRuleChange = (field: keyof VoucherRules, value: string) => {
    const numValue = parseInt(value) || 0;
    const updated = { ...rules, [field]: numValue };
    setRules(updated);
  };

  const handleSaveRules = () => {
    saveVoucherRules(rules);
    setSnack('発行ルールを保存しました');
  };

  return (
    <Box>
      <Typography variant="h5" gutterBottom>デジタル商品券マスタ管理</Typography>
      <Typography variant="body2" color="text.secondary" sx={{ mb: 3 }}>
        三者協議で決定された条件をシステムに反映し、逸脱を技術的に防止します。
      </Typography>

      <Typography variant="h6" sx={{ mb: 1 }}>金額プリセット</Typography>
      <TableContainer component={Paper} sx={{ mb: 4 }}>
        <Table size="small">
          <TableHead>
            <TableRow>
              <TableCell>表示名</TableCell>
              <TableCell>額面</TableCell>
              <TableCell>プレミアム率</TableCell>
              <TableCell>テナント</TableCell>
              <TableCell>有効/無効</TableCell>
              <TableCell>協議根拠</TableCell>
              <TableCell>更新日</TableCell>
            </TableRow>
          </TableHead>
          <TableBody>
            {presets.map((vp) => (
              <TableRow key={vp.presetId}>
                <TableCell>{vp.displayName}</TableCell>
                <TableCell>¥{vp.amount.toLocaleString()}</TableCell>
                <TableCell>{(vp.premiumRate * 100).toFixed(0)}%</TableCell>
                <TableCell><Chip label={vp.tenantId} size="small" variant="outlined" /></TableCell>
                <TableCell>
                  <Switch checked={vp.isActive} size="small" onChange={() => handleTogglePreset(vp.presetId, vp.displayName, vp.isActive)} />
                  <Chip label={vp.isActive ? '有効' : '無効'} size="small" color={vp.isActive ? 'success' : 'default'} sx={{ ml: 1 }} />
                </TableCell>
                <TableCell>{vp.decisionRef}</TableCell>
                <TableCell>{vp.updatedAt}</TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </TableContainer>

      <Typography variant="h6" sx={{ mb: 1 }}>発行ルール（ガードレール）</Typography>
      <Paper sx={{ p: 3, mb: 2 }}>
        <Grid container spacing={3}>
          <Grid item xs={12} sm={6} md={3}>
            <TextField fullWidth label="1回発行上限" value={rules.maxPerOperation} size="small" type="number" onChange={(e) => handleRuleChange('maxPerOperation', e.target.value)} />
          </Grid>
          <Grid item xs={12} sm={6} md={3}>
            <TextField fullWidth label="日次上限" value={rules.maxPerDay} size="small" type="number" onChange={(e) => handleRuleChange('maxPerDay', e.target.value)} />
          </Grid>
          <Grid item xs={12} sm={6} md={3}>
            <TextField fullWidth label="月次上限" value={rules.maxPerMonth} size="small" type="number" onChange={(e) => handleRuleChange('maxPerMonth', e.target.value)} />
          </Grid>
          <Grid item xs={12} sm={6} md={3}>
            <TextField fullWidth label="有効期限（日）" value={rules.validityDays} size="small" type="number" onChange={(e) => handleRuleChange('validityDays', e.target.value)} />
          </Grid>
          <Grid item xs={12} sm={6} md={3}>
            <TextField fullWidth label="自動承認タイムアウト（時間）" value={rules.autoApproveTimeoutHours} size="small" type="number" helperText="0=無効" onChange={(e) => handleRuleChange('autoApproveTimeoutHours', e.target.value)} />
          </Grid>
        </Grid>
        <Box sx={{ mt: 2 }}>
          <Button variant="contained" onClick={handleSaveRules}>ルールを保存</Button>
        </Box>
      </Paper>

      <Snackbar open={!!snack} autoHideDuration={3000} onClose={() => setSnack(null)}>
        <Alert severity="success" onClose={() => setSnack(null)}>{snack}</Alert>
      </Snackbar>
    </Box>
  );
}
