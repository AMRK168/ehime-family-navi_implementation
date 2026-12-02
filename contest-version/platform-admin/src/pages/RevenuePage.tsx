import { useState, useEffect } from 'react';
import { Box, Typography, Paper, Grid } from '@mui/material';
import { AreaChart, Area, LineChart, Line, XAxis, YAxis, CartesianGrid, Tooltip, ResponsiveContainer, Legend } from 'recharts';
import { getRevenueData } from '../store/localStorage';

export default function RevenuePage() {
  const [data, setData] = useState(getRevenueData());
  useEffect(() => { setData(getRevenueData()); }, []);

  const latest = data[data.length - 1] || { profit: 0, licenseFee: 0, revenueShare: 0, awsCost: 0 };
  const totalProfit = data.reduce((sum, d) => sum + d.profit, 0);

  return (
    <Box>
      <Typography variant="h5" gutterBottom>収益ダッシュボード</Typography>

      <Grid container spacing={3} sx={{ mb: 4 }}>
        <Grid item xs={12} sm={6} md={3}>
          <Paper sx={{ p: 2, textAlign: 'center' }}>
            <Typography variant="caption" color="text.secondary">今月の利益</Typography>
            <Typography variant="h5" color="success.main">¥{latest.profit.toLocaleString()}</Typography>
          </Paper>
        </Grid>
        <Grid item xs={12} sm={6} md={3}>
          <Paper sx={{ p: 2, textAlign: 'center' }}>
            <Typography variant="caption" color="text.secondary">累計利益</Typography>
            <Typography variant="h5" color="primary">¥{totalProfit.toLocaleString()}</Typography>
          </Paper>
        </Grid>
        <Grid item xs={12} sm={6} md={3}>
          <Paper sx={{ p: 2, textAlign: 'center' }}>
            <Typography variant="caption" color="text.secondary">ライセンス料/月</Typography>
            <Typography variant="h5">¥{latest.licenseFee.toLocaleString()}</Typography>
          </Paper>
        </Grid>
        <Grid item xs={12} sm={6} md={3}>
          <Paper sx={{ p: 2, textAlign: 'center' }}>
            <Typography variant="caption" color="text.secondary">レベニューシェア/月</Typography>
            <Typography variant="h5">¥{latest.revenueShare.toLocaleString()}</Typography>
          </Paper>
        </Grid>
      </Grid>

      <Paper sx={{ p: 3, mb: 4 }}>
        <Typography variant="h6" gutterBottom>収益推移</Typography>
        <ResponsiveContainer width="100%" height={300}>
          <AreaChart data={data}>
            <CartesianGrid strokeDasharray="3 3" /><XAxis dataKey="month" /><YAxis />
            <Tooltip formatter={(v: number) => `¥${v.toLocaleString()}`} /><Legend />
            <Area type="monotone" dataKey="profit" fill="#4caf50" stroke="#4caf50" fillOpacity={0.3} name="利益" />
            <Area type="monotone" dataKey="licenseFee" fill="#7c4dff" stroke="#7c4dff" fillOpacity={0.1} name="ライセンス料" />
            <Area type="monotone" dataKey="revenueShare" fill="#ff8c00" stroke="#ff8c00" fillOpacity={0.1} name="レベニューシェア" />
          </AreaChart>
        </ResponsiveContainer>
      </Paper>

      <Paper sx={{ p: 3 }}>
        <Typography variant="h6" gutterBottom>コスト vs 収入</Typography>
        <ResponsiveContainer width="100%" height={200}>
          <LineChart data={data}>
            <CartesianGrid strokeDasharray="3 3" /><XAxis dataKey="month" /><YAxis />
            <Tooltip formatter={(v: number) => `¥${v.toLocaleString()}`} /><Legend />
            <Line type="monotone" dataKey="awsCost" stroke="#f44336" strokeWidth={2} name="AWSコスト" />
            <Line type="monotone" dataKey="revenueShare" stroke="#ff8c00" strokeWidth={2} name="レベニューシェア" />
          </LineChart>
        </ResponsiveContainer>
      </Paper>
    </Box>
  );
}
