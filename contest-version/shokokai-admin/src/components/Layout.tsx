import { useState } from 'react';
import { Outlet, useNavigate, useLocation } from 'react-router-dom';
import {
  AppBar, Toolbar, Typography, Drawer, List, ListItemButton,
  ListItemIcon, ListItemText, Box, Divider, IconButton, Chip,
} from '@mui/material';
import {
  Dashboard, Store, RateReview, Report, Notifications,
  SupportAgent, Menu as MenuIcon, Language,
} from '@mui/icons-material';
import { CURRENT_ORGANIZATION, CURRENT_TENANT_ID } from '../auth/tenantGuard';

const DRAWER_WIDTH = 240;

const menuItems = [
  { text: 'KPIダッシュボード', icon: <Dashboard />, path: '/dashboard' },
  { text: '事業者管理', icon: <Store />, path: '/businesses' },
  { text: '申請審査', icon: <RateReview />, path: '/businesses/review' },
  { text: '投稿モデレーション', icon: <Report />, path: '/moderation' },
  { text: 'レポート生成', icon: <Report />, path: '/reports' },
  { text: 'お知らせ配信', icon: <Notifications />, path: '/notifications' },
  { text: 'ユーザーサポート', icon: <SupportAgent />, path: '/support' },
  { text: 'イベントソース管理', icon: <Language />, path: '/event-sources' },
];

export default function Layout() {
  const [drawerOpen, setDrawerOpen] = useState(true);
  const navigate = useNavigate();
  const location = useLocation();

  return (
    <Box sx={{ display: 'flex' }}>
      <AppBar position="fixed" sx={{ zIndex: (theme) => theme.zIndex.drawer + 1 }}>
        <Toolbar>
          <IconButton color="inherit" onClick={() => setDrawerOpen(!drawerOpen)} edge="start" sx={{ mr: 2 }}>
            <MenuIcon />
          </IconButton>
          <Typography variant="h6" noWrap>
            商工会管理システム — えひめファミリーナビ
          </Typography>
          <Box sx={{ flexGrow: 1 }} />
          <Chip label={CURRENT_ORGANIZATION} color="secondary" size="small" sx={{ mr: 1 }} />
          <Chip label={CURRENT_TENANT_ID} variant="outlined" size="small" />
        </Toolbar>
      </AppBar>

      <Drawer
        variant="persistent"
        open={drawerOpen}
        sx={{
          width: DRAWER_WIDTH,
          flexShrink: 0,
          '& .MuiDrawer-paper': { width: DRAWER_WIDTH, boxSizing: 'border-box' },
        }}
      >
        <Toolbar />
        <Divider />
        <List>
          {menuItems.map((item) => (
            <ListItemButton
              key={item.path}
              selected={location.pathname === item.path}
              onClick={() => navigate(item.path)}
            >
              <ListItemIcon>{item.icon}</ListItemIcon>
              <ListItemText primary={item.text} />
            </ListItemButton>
          ))}
        </List>
      </Drawer>

      <Box component="main" sx={{ flexGrow: 1, p: 3, ml: drawerOpen ? `${DRAWER_WIDTH}px` : 0 }}>
        <Toolbar />
        <Outlet />
      </Box>
    </Box>
  );
}
