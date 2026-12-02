import { useState, useEffect } from 'react';
import { Box, Typography, Paper, Table, TableBody, TableCell, TableContainer, TableHead, TableRow } from '@mui/material';
import { BarChart, Bar, XAxis, YAxis, CartesianGrid, Tooltip, ResponsiveContainer, Legend } from 'recharts';
import { getModerationMetrics } from '../store/localStorage';

export default function AiModerationPage() {
  const [metrics, setMetrics] = useState(getModerationMetrics());
  useEffect(() => { setMetrics(getModerationMetrics()); }, []);

  return (
    <Box>
      <Typography variant="h5" gutterBottom>AIモデレーション管理</Typography>
      <Typography variant="body2" color="text.secondary" sx={{ mb: 3 }}>
        投稿フィルタリングの精度を監視。NGワード辞書・プロンプトの調整判断に使用。
      </Typography>
      <Paper sx={{ p: 3, mb: 4 }}>
        <Typography variant="h6" gutterBottom>週次 精度推移</Typography>
        <ResponsiveContainer width="100%" height={250}>
          <BarChart data={metrics}>
            <CartesianGrid strokeDasharray="3 3" /><XAxis dataKey="week" /><YAxis /><Tooltip /><Legend />
            <Bar dataKey="truePositive" fill="#4caf50" name="True Positive" />
            <Bar dataKey="falsePositive" fill="#ff9800" name="False Positive" />
            <Bar dataKey="falseNegative" fill="#f44336" name="False Negative" />
          </BarChart>
        </ResponsiveContainer>
      </Paper>
      <TableContainer component={Paper}>
        <Table size="small">
          <TableHead>
            <TableRow><TableCell>週</TableCell><TableCell>総数</TableCell><TableCell>Precision</TableCell><TableCell>Recall</TableCell><TableCell>TP</TableCell><TableCell>FP</TableCell><TableCell>FN</TableCell></TableRow>
          </TableHead>
          <TableBody>
            {metrics.map((m) => (
              <TableRow key={m.week}>
                <TableCell>{m.week}</TableCell><TableCell>{m.totalReviewed}</TableCell>
                <TableCell>{(m.precision * 100).toFixed(0)}%</TableCell><TableCell>{(m.recall * 100).toFixed(0)}%</TableCell>
                <TableCell>{m.truePositive}</TableCell><TableCell>{m.falsePositive}</TableCell><TableCell>{m.falseNegative}</TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </TableContainer>
    </Box>
  );
}
