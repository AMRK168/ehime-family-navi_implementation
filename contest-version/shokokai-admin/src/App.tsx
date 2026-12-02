import { Routes, Route, Navigate } from 'react-router-dom';
import Layout from './components/Layout';
import DashboardPage from './pages/DashboardPage';
import BusinessListPage from './pages/BusinessListPage';
import BusinessReviewPage from './pages/BusinessReviewPage';
import ModerationPage from './pages/ModerationPage';
import ReportPage from './pages/ReportPage';
import NotificationPage from './pages/NotificationPage';
import UserSupportPage from './pages/UserSupportPage';
import EventSourcePage from './pages/EventSourcePage';

function App() {
  return (
    <Routes>
      <Route path="/" element={<Layout />}>
        <Route index element={<Navigate to="/dashboard" replace />} />
        <Route path="dashboard" element={<DashboardPage />} />
        <Route path="businesses" element={<BusinessListPage />} />
        <Route path="businesses/review" element={<BusinessReviewPage />} />
        <Route path="moderation" element={<ModerationPage />} />
        <Route path="reports" element={<ReportPage />} />
        <Route path="notifications" element={<NotificationPage />} />
        <Route path="support" element={<UserSupportPage />} />
        <Route path="event-sources" element={<EventSourcePage />} />
      </Route>
    </Routes>
  );
}

export default App;
