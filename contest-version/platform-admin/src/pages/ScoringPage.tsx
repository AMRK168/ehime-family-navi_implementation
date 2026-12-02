import { useState, useEffect } from 'react';
import { Box, Typography, Paper, Table, TableBody, TableCell, TableContainer, TableHead, TableRow, LinearProgress, Chip } from '@mui/material';
import { getBusinessScores } from '../store/localStorage';

function ScoreBar({ value }: { value: number }) {
  const color = value >= 80 ? 'success' : value >= 60 ? 'warning' : 'error';
  return (
    <Box sx={{ display: 'flex', alignItems: 'center', gap: 1 }}>
      <LinearProgress variant="determinate" value={value} color={color} sx={{ flex: 1, height: 8, borderRadius: 4 }} />
      <Typography variant="caption" sx={{ minWidth: 30 }}>{value}</Typography>
    </Box>
  );
}

export default function ScoringPage() {
  const [scores, setScores] = useState(getBusinessScores());
  useEffect(() => { setScores(getBusinessScores()); }, []);

  return (
    <Box>
      <Typography variant="h5" gutterBottom>スコアリング管理</Typography>
      <Typography variant="body2" color="text.secondary" sx={{ mb: 3 }}>
        事業者の地域住民からの支持度をリアルタイムでスコアリング。
      </Typography>
      <TableContainer component={Paper}>
        <Table>
          <TableHead>
            <TableRow>
              <TableCell>事業者名</TableCell><TableCell>ティア</TableCell>
              <TableCell>総合</TableCell><TableCell>チェックイン</TableCell>
              <TableCell>レビュー</TableCell><TableCell>エンゲージメント</TableCell>
            </TableRow>
          </TableHead>
          <TableBody>
            {scores.sort((a, b) => b.overallScore - a.overallScore).map((biz) => (
              <TableRow key={biz.businessId}>
                <TableCell>{biz.businessName}</TableCell>
                <TableCell><Chip label={biz.tier} size="small" /></TableCell>
                <TableCell><ScoreBar value={biz.overallScore} /></TableCell>
                <TableCell><ScoreBar value={biz.checkinScore} /></TableCell>
                <TableCell><ScoreBar value={biz.reviewScore} /></TableCell>
                <TableCell><ScoreBar value={biz.engagementScore} /></TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </TableContainer>
    </Box>
  );
}
