import { useState, useEffect } from 'react';
import { Box, Typography, Card, CardContent, CardActions, Button, Chip, LinearProgress, Grid, Snackbar, Alert } from '@mui/material';
import { dataSource } from '../store/dataSource';
import type { FlaggedPost } from '../types';

export default function ModerationPage() {
  const [posts, setPosts] = useState<FlaggedPost[]>([]);
  const [snack, setSnack] = useState<{ message: string; severity: 'success' | 'error' } | null>(null);

  const loadPosts = async () => {
    const data = await dataSource.getFlaggedPosts();
    setPosts(data);
  };

  useEffect(() => {
    loadPosts();
  }, []);

  const handleApprove = async (postId: string) => {
    try {
      await dataSource.approvePost(postId);
      await loadPosts();
      setSnack({ message: '投稿を公開許可しました', severity: 'success' });
    } catch (err) {
      console.error('[ModerationPage] approvePost failed:', err);
      setSnack({ message: '承認に失敗しました。ネットワークエラーが発生しました', severity: 'error' });
    }
  };

  const handleDelete = async (postId: string) => {
    try {
      await dataSource.deletePost(postId);
      await loadPosts();
      setSnack({ message: '投稿を削除しました', severity: 'success' });
    } catch (err) {
      console.error('[ModerationPage] deletePost failed:', err);
      setSnack({ message: '削除に失敗しました。ネットワークエラーが発生しました', severity: 'error' });
    }
  };

  const pending = posts.filter((p) => p.status === 'pending');
  const processed = posts.filter((p) => p.status !== 'pending');

  return (
    <Box>
      <Typography variant="h5" gutterBottom>投稿モデレーション</Typography>
      <Typography variant="body2" color="text.secondary" sx={{ mb: 3 }}>
        AIが「要確認」と判定した投稿を人間が最終判断します。
        ※投稿者の個人情報（名前・メールアドレス等）は表示されません。
      </Typography>

      {/* 未処理 */}
      <Typography variant="h6" sx={{ mb: 1 }}>要確認（{pending.length}件）</Typography>
      <Grid container spacing={3} sx={{ mb: 4 }}>
        {pending.map((post) => (
          <Grid item xs={12} md={6} key={post.id}>
            <Card variant="outlined">
              <CardContent>
                <Box sx={{ display: 'flex', justifyContent: 'space-between', mb: 1 }}>
                  <Typography variant="subtitle2">スポット: {post.spotName}</Typography>
                  <Chip
                    label={`AI確信度: ${Math.round(post.aiConfidence * 100)}%`}
                    color={post.aiConfidence > 0.7 ? 'error' : 'warning'}
                    size="small"
                  />
                </Box>
                <LinearProgress
                  variant="determinate"
                  value={post.aiConfidence * 100}
                  color={post.aiConfidence > 0.7 ? 'error' : 'warning'}
                  sx={{ height: 6, borderRadius: 3, mb: 1 }}
                />
                <Typography variant="body2" sx={{ p: 1, bgcolor: 'grey.100', borderRadius: 1 }}>
                  {post.postContent}
                </Typography>
                <Typography variant="caption" color="text.secondary" sx={{ mt: 1, display: 'block' }}>
                  検出理由: {post.flagReason} | {new Date(post.flaggedAt).toLocaleString('ja-JP')}
                </Typography>
              </CardContent>
              <CardActions>
                <Button variant="contained" color="success" size="small" onClick={() => handleApprove(post.id)}>
                  公開許可
                </Button>
                <Button variant="outlined" color="error" size="small" onClick={() => handleDelete(post.id)}>
                  削除
                </Button>
              </CardActions>
            </Card>
          </Grid>
        ))}
        {pending.length === 0 && (
          <Grid item xs={12}><Typography color="text.secondary">確認待ちの投稿はありません。</Typography></Grid>
        )}
      </Grid>

      {/* 処理済み */}
      {processed.length > 0 && (
        <>
          <Typography variant="h6" sx={{ mb: 1 }}>処理済み</Typography>
          <Grid container spacing={2}>
            {processed.map((post) => (
              <Grid item xs={12} md={6} key={post.id}>
                <Card variant="outlined" sx={{ opacity: 0.6 }}>
                  <CardContent>
                    <Box sx={{ display: 'flex', justifyContent: 'space-between' }}>
                      <Typography variant="body2">{post.spotName}: {post.postContent.slice(0, 30)}...</Typography>
                      <Chip label={post.status === 'approved' ? '公開' : '削除済'} color={post.status === 'approved' ? 'success' : 'error'} size="small" />
                    </Box>
                  </CardContent>
                </Card>
              </Grid>
            ))}
          </Grid>
        </>
      )}

      <Snackbar open={!!snack} autoHideDuration={3000} onClose={() => setSnack(null)}>
        <Alert severity={snack?.severity || 'success'} onClose={() => setSnack(null)}>{snack?.message}</Alert>
      </Snackbar>
    </Box>
  );
}
