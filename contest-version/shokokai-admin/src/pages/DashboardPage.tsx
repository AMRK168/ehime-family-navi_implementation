import { Box, Grid, Paper, Typography } from '@mui/material';
import { LineChart, Line, XAxis, YAxis, CartesianGrid, Tooltip, ResponsiveContainer } from 'recharts';
import { getKpiData } from '../store/localStorage';

function StatCard({ label, value, unit }: { label: string; value: number; unit?: string }) {
  return (
    <Paper sx={{ p: 3, textAlign: 'center' }}>
      <Typography variant="body2" color="text.secondary">{label}</Typography>
      <Typography variant="h4" fontWeight="bold" color="primary">
        {value.toLocaleString()}{unit && <Typography component="span" variant="body1"> {unit}</Typography>}
      </Typography>
    </Paper>
  );
}

export default function DashboardPage() {
  const kpiData = getKpiData();
  const latest = kpiData[kpiData.length - 1] || { mau: 0, dau: 0, checkins: 0, newUsers: 0, activeBusinesses: 0, posts: 0, date: '' };

  return (
    <Box>
      <Typography variant="h5" gutterBottom>KPIダッシュボード</Typography>

      <Grid container spacing={3} sx={{ mb: 4 }}>
        <Grid item xs={12} sm={6} md={2}>
          <StatCard label="MAU" value={latest.mau} unit="人" />
        </Grid>
        <Grid item xs={12} sm={6} md={2}>
          <StatCard label="DAU" value={latest.dau} unit="人" />
        </Grid>
        <Grid item xs={12} sm={6} md={2}>
          <StatCard label="月間チェックイン" value={latest.checkins} unit="回" />
        </Grid>
        <Grid item xs={12} sm={6} md={2}>
          <StatCard label="新規登録" value={latest.newUsers} unit="人" />
        </Grid>
        <Grid item xs={12} sm={6} md={2}>
          <StatCard label="アクティブ事業者" value={latest.activeBusinesses} unit="社" />
        </Grid>
        <Grid item xs={12} sm={6} md={2}>
          <StatCard label="投稿数" value={latest.posts} unit="件" />
        </Grid>
      </Grid>

      <Paper sx={{ p: 3 }}>
        <Typography variant="h6" gutterBottom>MAU推移</Typography>
        <ResponsiveContainer width="100%" height={300}>
          <LineChart data={kpiData}>
            <CartesianGrid strokeDasharray="3 3" />
            <XAxis dataKey="date" />
            <YAxis />
            <Tooltip />
            <Line type="monotone" dataKey="mau" stroke="#FF8C00" strokeWidth={2} name="MAU" />
            <Line type="monotone" dataKey="checkins" stroke="#4CAF50" strokeWidth={2} name="チェックイン" />
          </LineChart>
        </ResponsiveContainer>
      </Paper>
    </Box>
  );
}
