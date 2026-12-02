import { useState, useEffect } from 'react';
import {
  Box, Typography, Card, CardContent, CardActions, Button, Chip, Grid, TextField, Snackbar, Alert,
} from '@mui/material';
import { getChangeRequests, updateChangeRequest } from '../store/localStorage';

const priorityColors = {
  low: 'default' as const,
  medium: 'warning' as const,
  high: 'error' as const,
};

export default function ChangeRequestPage() {
  const [requests, setRequests] = useState(getChangeRequests());
  const [snack, setSnack] = useState<string | null>(null);

  useEffect(() => { setRequests(getChangeRequests()); }, []);

  const handleAction = (id: string, status: 'approved' | 'rejected', title: string) => {
    updateChangeRequest(id, status);
    setRequests(getChangeRequests());
    setSnack(`「${title}」を${status === 'approved' ? '承認' : '却下'}しました`);
  };

  const pending = requests.filter((r) => r.status === 'pending');
  const processed = requests.filter((r) => r.status !== 'pending');

  return (
    <Box>
      <Typography variant="h5" gutterBottom>仕様変更承認</Typography>
      <Typography variant="body2" color="text.secondary" sx={{ mb: 3 }}>
        商工会・SIerからの仕様変更リクエストを管理。最終判断のYes/Noを行います。
      </Typography>

      <Typography variant="h6" sx={{ mb: 1 }}>未処理（{pending.length}件）</Typography>
      <Grid container spacing={3} sx={{ mb: 4 }}>
        {pending.map((req) => (
          <Grid item xs={12} md={6} key={req.id}>
            <Card variant="outlined">
              <CardContent>
                <Box sx={{ display: 'flex', justifyContent: 'space-between', mb: 1 }}>
                  <Typography variant="subtitle1" fontWeight="bold">{req.title}</Typography>
                  <Chip label={req.priority} color={priorityColors[req.priority]} size="small" />
                </Box>
                <Typography variant="body2" color="text.secondary" sx={{ mb: 1 }}>依頼者: {req.requester}</Typography>
                <Typography variant="body2">{req.description}</Typography>
                <Typography variant="caption" color="text.secondary" sx={{ mt: 1, display: 'block' }}>申請日: {req.requestedAt}</Typography>
              </CardContent>
              <CardActions>
                <Button variant="contained" color="success" size="small" onClick={() => handleAction(req.id, 'approved', req.title)}>承認</Button>
                <Button variant="outlined" color="error" size="small" onClick={() => handleAction(req.id, 'rejected', req.title)}>却下</Button>
              </CardActions>
            </Card>
          </Grid>
        ))}
        {pending.length === 0 && <Grid item xs={12}><Typography color="text.secondary">未処理のリクエストはありません。</Typography></Grid>}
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
                      <Typography variant="body2">{req.title}</Typography>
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
