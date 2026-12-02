import { useState, useEffect, useCallback } from 'react';
import {
  Box, Typography, Paper, Table, TableBody, TableCell, TableContainer,
  TableHead, TableRow, Switch, Chip, Snackbar, Alert, CircularProgress,
} from '@mui/material';
import { dataSource } from '../store/dataSource';
import type { FeatureFlag } from '../types';

function formatDate(dateStr: string | null | undefined): string {
  if (!dateStr) return '—';
  const date = new Date(dateStr);
  if (isNaN(date.getTime())) return '—';
  return date.toLocaleString('ja-JP');
}

function displayValue(value: string | null | undefined): string {
  return value || '—';
}

export default function FeatureFlagsPage() {
  const [flags, setFlags] = useState<FeatureFlag[]>([]);
  const [loading, setLoading] = useState(true);
  const [snack, setSnack] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const loadFlags = useCallback(async () => {
    try {
      const data = await dataSource.getFeatureFlags();
      setFlags(data);
      setError(null);
    } catch {
      setError('フラグの取得に失敗しました');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => { loadFlags(); }, [loadFlags]);

  const handleToggle = async (key: string, label: string, currentState: boolean) => {
    try {
      await dataSource.toggleFeatureFlag(key);
      await loadFlags();
      setSnack(`${label} を ${!currentState ? 'ON' : 'OFF'} にしました`);
    } catch {
      setError('フラグの切り替えに失敗しました');
    }
  };

  if (loading) {
    return (
      <Box display="flex" justifyContent="center" alignItems="center" minHeight="200px">
        <CircularProgress />
      </Box>
    );
  }

  return (
    <Box>
      <Typography variant="h5" gutterBottom>フィーチャーフラグ管理</Typography>
      <Typography variant="body2" color="text.secondary" sx={{ mb: 3 }}>
        機能のON/OFFをデプロイなしに切り替えます。
      </Typography>

      <TableContainer component={Paper}>
        <Table>
          <TableHead>
            <TableRow>
              <TableCell>フラグキー</TableCell>
              <TableCell>機能名</TableCell>
              <TableCell align="center">状態</TableCell>
              <TableCell>最終更新</TableCell>
              <TableCell>更新者</TableCell>
            </TableRow>
          </TableHead>
          <TableBody>
            {flags.map((flag) => (
              <TableRow key={flag.key}>
                <TableCell><code>{flag.key}</code></TableCell>
                <TableCell>{flag.label}</TableCell>
                <TableCell align="center">
                  <Switch checked={flag.enabled} onChange={() => handleToggle(flag.key, flag.label, flag.enabled)} color="secondary" />
                  <Chip label={flag.enabled ? 'ON' : 'OFF'} color={flag.enabled ? 'success' : 'default'} size="small" sx={{ ml: 1 }} />
                </TableCell>
                <TableCell>{formatDate(flag.updatedAt)}</TableCell>
                <TableCell>{displayValue(flag.updatedBy)}</TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </TableContainer>

      <Snackbar open={!!snack} autoHideDuration={3000} onClose={() => setSnack(null)}>
        <Alert severity="info" onClose={() => setSnack(null)}>{snack}</Alert>
      </Snackbar>
      <Snackbar open={!!error} autoHideDuration={5000} onClose={() => setError(null)}>
        <Alert severity="error" onClose={() => setError(null)}>{error}</Alert>
      </Snackbar>
    </Box>
  );
}
