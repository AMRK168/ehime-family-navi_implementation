import { useState, useEffect } from 'react';
import { Box, Typography, Grid, Paper, Chip, Table, TableBody, TableCell, TableContainer, TableHead, TableRow, LinearProgress, Alert, Button, Snackbar, CircularProgress } from '@mui/material';
import { LineChart, Line, XAxis, YAxis, CartesianGrid, Tooltip, ResponsiveContainer } from 'recharts';
import { dataSource } from '../store/dataSource';
import { getRevenueData, getCostAlerts, getAuditLogs, getTenants, acknowledgeCostAlert } from '../store/localStorage';
import type { KpiSummary } from '../types';

const budgetThresholds = [
  { level: '情報', threshold: '50%', action: 'メール通知', color: 'info' as const },
  { level: '警告', threshold: '80%', action: 'スマホプッシュ通知', color: 'warning' as const },
  { level: '緊急', threshold: '100%', action: 'Slack + プッシュ通知', color: 'error' as const },
  { level: '全停止', threshold: '120%', action: 'Lambda Concurrency = 0', color: 'error' as const },
];

const apiLimits = [
  { item: 'デフォルトレート制限', value: '100 req/秒' },
  { item: 'バースト許容量', value: '200 req' },
  { item: '1IPあたり制限（WAF）', value: '10 req/秒' },
  { item: '月間リクエスト上限', value: '500万 req/月' },
  { item: 'Lambda同時実行上限', value: '50' },
  { item: 'Lambdaタイムアウト', value: '30秒' },
];

export default function SystemMonitorPage() {
  const [revenueData, setRevenueData] = useState(getRevenueData());
  const [costAlerts, setCostAlerts] = useState(getCostAlerts());
  const [auditLogs, setAuditLogs] = useState(getAuditLogs());
  const [tenants, setTenants] = useState(getTenants());
  const [snack, setSnack] = useState<string | null>(null);
  const [kpiData, setKpiData] = useState<KpiSummary | null>(null);
  const [kpiLoading, setKpiLoading] = useState(true);
  const [kpiError, setKpiError] = useState<string | null>(null);

  useEffect(() => {
    setRevenueData(getRevenueData());
    setCostAlerts(getCostAlerts());
    setAuditLogs(getAuditLogs());
    setTenants(getTenants());

    dataSource.getKpiSummary()
      .then((data) => { setKpiData(data); setKpiError(null); })
      .catch(() => { setKpiError('KPIデータの取得に失敗しました'); })
      .finally(() => { setKpiLoading(false); });
  }, []);

  const tenant = tenants[0] || { currentCostUsd: 0, monthlyBudgetUsd: 50 };
  const budgetUsagePercent = tenant.monthlyBudgetUsd > 0 ? Math.round((tenant.currentCostUsd / tenant.monthlyBudgetUsd) * 100) : 0;

  const handleAcknowledge = (id: string) => {
    acknowledgeCostAlert(id);
    setCostAlerts(getCostAlerts());
    setSnack('アラートを確認済みにしました');
  };

  return (
    <Box>
      <Typography variant="h5" gutterBottom>システム監視</Typography>

      {/* KPI概要セクション */}
      <Paper sx={{ p: 3, mb: 4 }}>
        <Typography variant="h6" gutterBottom>KPI概要</Typography>
        {kpiLoading ? (
          <Box display="flex" justifyContent="center" py={3}><CircularProgress /></Box>
        ) : kpiError ? (
          <Alert severity="error">{kpiError}</Alert>
        ) : kpiData ? (
          <Grid container spacing={2}>
            <Grid item xs={6} md={3}>
              <Paper sx={{ p: 2, textAlign: 'center', bgcolor: 'primary.dark' }}>
                <Typography variant="caption" color="primary.contrastText">MAU</Typography>
                <Typography variant="h4" color="primary.contrastText">{kpiData.mau.toLocaleString()}</Typography>
              </Paper>
            </Grid>
            <Grid item xs={6} md={3}>
              <Paper sx={{ p: 2, textAlign: 'center', bgcolor: 'secondary.dark' }}>
                <Typography variant="caption" color="secondary.contrastText">チェックイン数</Typography>
                <Typography variant="h4" color="secondary.contrastText">{kpiData.checkinCount.toLocaleString()}</Typography>
              </Paper>
            </Grid>
            <Grid item xs={6} md={3}>
              <Paper sx={{ p: 2, textAlign: 'center', bgcolor: 'success.dark' }}>
                <Typography variant="caption" color="success.contrastText">投稿数</Typography>
                <Typography variant="h4" color="success.contrastText">{kpiData.postCount.toLocaleString()}</Typography>
              </Paper>
            </Grid>
            <Grid item xs={6} md={3}>
              <Paper sx={{ p: 2, textAlign: 'center', bgcolor: 'info.dark' }}>
                <Typography variant="caption" color="info.contrastText">ユーザー数</Typography>
                <Typography variant="h4" color="info.contrastText">{kpiData.userCount.toLocaleString()}</Typography>
              </Paper>
            </Grid>
          </Grid>
        ) : null}
      </Paper>

      {costAlerts.filter((a) => !a.acknowledged).map((alert) => (
        <Alert key={alert.id} severity="warning" sx={{ mb: 2 }} action={<Button size="small" onClick={() => handleAcknowledge(alert.id)}>確認済み</Button>}>
          【{alert.level.toUpperCase()}】{alert.message}
        </Alert>
      ))}

      <Paper sx={{ p: 3, mb: 4 }}>
        <Typography variant="h6" gutterBottom>月額予算 使用状況</Typography>
        <Box sx={{ display: 'flex', alignItems: 'center', gap: 2, mb: 1 }}>
          <Box sx={{ flex: 1 }}>
            <LinearProgress variant="determinate" value={Math.min(budgetUsagePercent, 100)} color={budgetUsagePercent > 80 ? 'error' : budgetUsagePercent > 50 ? 'warning' : 'success'} sx={{ height: 12, borderRadius: 6 }} />
          </Box>
          <Typography variant="h6">{budgetUsagePercent}%</Typography>
        </Box>
        <Typography variant="body2" color="text.secondary">${tenant.currentCostUsd} / ${tenant.monthlyBudgetUsd}</Typography>
      </Paper>

      <Grid container spacing={3} sx={{ mb: 4 }}>
        <Grid item xs={12} md={6}>
          <Paper sx={{ p: 3 }}>
            <Typography variant="h6" gutterBottom>コストアラート 閾値</Typography>
            <Table size="small">
              <TableHead><TableRow><TableCell>レベル</TableCell><TableCell>閾値</TableCell><TableCell>アクション</TableCell></TableRow></TableHead>
              <TableBody>
                {budgetThresholds.map((t) => (
                  <TableRow key={t.threshold}><TableCell><Chip label={t.level} color={t.color} size="small" /></TableCell><TableCell>{t.threshold}</TableCell><TableCell>{t.action}</TableCell></TableRow>
                ))}
              </TableBody>
            </Table>
          </Paper>
        </Grid>
        <Grid item xs={12} md={6}>
          <Paper sx={{ p: 3 }}>
            <Typography variant="h6" gutterBottom>API / Lambda 制限値</Typography>
            <Table size="small">
              <TableHead><TableRow><TableCell>項目</TableCell><TableCell>設定値</TableCell></TableRow></TableHead>
              <TableBody>
                {apiLimits.map((l) => (<TableRow key={l.item}><TableCell>{l.item}</TableCell><TableCell><code>{l.value}</code></TableCell></TableRow>))}
              </TableBody>
            </Table>
          </Paper>
        </Grid>
      </Grid>

      <Paper sx={{ p: 3, mb: 4 }}>
        <Typography variant="h6" gutterBottom>AWS コスト推移</Typography>
        <ResponsiveContainer width="100%" height={200}>
          <LineChart data={revenueData}>
            <CartesianGrid strokeDasharray="3 3" /><XAxis dataKey="month" /><YAxis />
            <Tooltip formatter={(v: number) => `¥${v.toLocaleString()}`} />
            <Line type="monotone" dataKey="awsCost" stroke="#f44336" strokeWidth={2} name="AWS費用" />
          </LineChart>
        </ResponsiveContainer>
      </Paper>

      <Paper sx={{ p: 3 }}>
        <Typography variant="h6" gutterBottom>監査ログ</Typography>
        <TableContainer>
          <Table size="small">
            <TableHead><TableRow><TableCell>日時</TableCell><TableCell>ユーザー</TableCell><TableCell>操作</TableCell><TableCell>結果</TableCell><TableCell>詳細</TableCell></TableRow></TableHead>
            <TableBody>
              {auditLogs.map((log) => (
                <TableRow key={log.id} sx={{ bgcolor: log.result === 'denied' ? 'error.dark' : undefined }}>
                  <TableCell>{new Date(log.timestamp).toLocaleString('ja-JP')}</TableCell>
                  <TableCell>{log.userId}</TableCell>
                  <TableCell>{log.action}</TableCell>
                  <TableCell><Chip label={log.result === 'success' ? '成功' : '拒否'} color={log.result === 'success' ? 'success' : 'error'} size="small" /></TableCell>
                  <TableCell sx={{ maxWidth: 250, overflow: 'hidden', textOverflow: 'ellipsis' }}>{log.reason || '—'}</TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </TableContainer>
      </Paper>

      <Snackbar open={!!snack} autoHideDuration={3000} onClose={() => setSnack(null)}>
        <Alert severity="success" onClose={() => setSnack(null)}>{snack}</Alert>
      </Snackbar>
    </Box>
  );
}
