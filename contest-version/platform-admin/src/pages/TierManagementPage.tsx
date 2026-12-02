import { useState, useEffect } from 'react';
import {
  Box, Typography, Paper, Table, TableBody, TableCell, TableContainer,
  TableHead, TableRow, Chip, Button, Card, CardContent, CardActions, Grid, Snackbar, Alert,
} from '@mui/material';
import { getTierDefinitions, getTierRequests, updateTierRequest } from '../store/localStorage';

export default function TierManagementPage() {
  const [definitions, setDefinitions] = useState(getTierDefinitions());
  const [requests, setRequests] = useState(getTierRequests());
  const [snack, setSnack] = useState<string | null>(null);

  useEffect(() => {
    setDefinitions(getTierDefinitions());
    setRequests(getTierRequests());
  }, []);

  const handleAction = (id: string, status: 'approved' | 'rejected', name: string) => {
    updateTierRequest(id, status);
    setRequests(getTierRequests());
    setSnack(`${name} を${status === 'approved' ? '承認' : '却下'}しました`);
  };

  const pending = requests.filter((r) => r.status === 'pending');
  const processed = requests.filter((r) => r.status !== 'pending');

  return (
    <Box>
      <Typography variant="h5" gutterBottom>ティア管理</Typography>

      <Typography variant="h6" sx={{ mt: 3, mb: 1 }}>ティア定義</Typography>
      <TableContainer component={Paper} sx={{ mb: 4 }}>
        <Table size="small">
          <TableHead>
            <TableRow>
              <TableCell>ティア</TableCell>
              <TableCell>ラベル</TableCell>
              <TableCell>判定基準</TableCell>
              <TableCell>解放機能</TableCell>
              <TableCell>登録事業者数</TableCell>
            </TableRow>
          </TableHead>
          <TableBody>
            {definitions.map((t) => (
              <TableRow key={t.tier}>
                <TableCell><Chip label={t.tier.toUpperCase()} size="small" /></TableCell>
                <TableCell>{t.label}</TableCell>
                <TableCell>{t.criteria}</TableCell>
                <TableCell>{t.enabledFeatures.join(', ')}</TableCell>
                <TableCell>{t.businessCount}社</TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </TableContainer>

      <Typography variant="h6" sx={{ mb: 1 }}>ティア昇格リクエスト（未処理: {pending.length}件）</Typography>
      <Grid container spacing={2} sx={{ mb: 4 }}>
        {pending.map((req) => (
          <Grid item xs={12} md={6} key={req.id}>
            <Card variant="outlined">
              <CardContent>
                <Typography variant="subtitle1" fontWeight="bold">{req.businessName}</Typography>
                <Box sx={{ display: 'flex', gap: 1, my: 1 }}>
                  <Chip label={req.currentTier} size="small" />
                  <Typography>→</Typography>
                  <Chip label={req.requestedTier} color="primary" size="small" />
                </Box>
                <Typography variant="body2">{req.reason}</Typography>
                <Typography variant="caption" color="text.secondary">申請日: {req.requestedAt}</Typography>
              </CardContent>
              <CardActions>
                <Button variant="contained" color="success" size="small" onClick={() => handleAction(req.id, 'approved', req.businessName)}>承認</Button>
                <Button variant="outlined" color="error" size="small" onClick={() => handleAction(req.id, 'rejected', req.businessName)}>却下</Button>
              </CardActions>
            </Card>
          </Grid>
        ))}
        {pending.length === 0 && <Grid item xs={12}><Typography color="text.secondary">未処理のリクエストはありません</Typography></Grid>}
      </Grid>

      {processed.length > 0 && (
        <>
          <Typography variant="h6" sx={{ mb: 1 }}>処理済み</Typography>
          <Grid container spacing={2}>
            {processed.map((req) => (
              <Grid item xs={12} md={4} key={req.id}>
                <Card variant="outlined" sx={{ opacity: 0.6 }}>
                  <CardContent>
                    <Box sx={{ display: 'flex', justifyContent: 'space-between' }}>
                      <Typography variant="body2">{req.businessName}</Typography>
                      <Chip label={req.status === 'approved' ? '承認' : '却下'} color={req.status === 'approved' ? 'success' : 'error'} size="small" />
                    </Box>
                  </CardContent>
                </Card>
              </Grid>
            ))}
          </Grid>
        </>
      )}

      <Snackbar open={!!snack} autoHideDuration={3000} onClose={() => setSnack(null)}>
        <Alert severity="success" onClose={() => setSnack(null)}>{snack}</Alert>
      </Snackbar>
    </Box>
  );
}
