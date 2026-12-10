import { lazy, Suspense, useLayoutEffect, useRef } from "react";
import { BrowserRouter, Routes, Route, Navigate, useLocation } from "react-router-dom";
import { NuqsAdapter } from "nuqs/adapters/react-router/v7";
import Layout from "./components/Layout";
import ErrorBoundary from "./components/ErrorBoundary";
import MemosList from "./pages/MemosList";
import MemoDetail from "./pages/MemoDetail";
import TasksList from "./pages/TasksList";
import TaskDetail from "./pages/TaskDetail";
import ProjectDefaultRedirect from "./components/ProjectDefaultRedirect";
import { ArticleList } from "./pages/Articles/ArticleList";
import { ArticleReader } from "./pages/Articles/ArticleReader";
import LoadingState from "./components/LoadingState";
import { useAppUpdateAvailable } from "./components/AppUpdateNotice";
import { mermaidViewerPath, type MermaidViewerLocationState } from "./utils/mermaidViewerRoute";

const MermaidDiagramPage = lazy(() => import("./pages/MermaidDiagramPage"));
const MemoNew = lazy(() => import("./pages/MemoNew"));
const MemoEdit = lazy(() => import("./pages/MemoEdit"));
const TaskNew = lazy(() => import("./pages/TaskNew"));
const TaskEdit = lazy(() => import("./pages/TaskEdit"));
const ProjectsList = lazy(() => import("./pages/ProjectsList"));
const ProjectNew = lazy(() => import("./pages/ProjectNew"));
const ProjectDetail = lazy(() => import("./pages/ProjectDetail"));
const KanbanView = lazy(() => import("./pages/KanbanView"));
const ListView = lazy(() => import("./pages/ListView"));
const Calendar = lazy(() => import("./pages/Calendar"));
const ArticleNew = lazy(() => import("./pages/Articles/ArticleNew"));
const TemplatesList = lazy(() => import("./pages/Templates/TemplatesList"));
const TemplateNew = lazy(() => import("./pages/Templates/TemplateNew"));
const TemplateDetail = lazy(() => import("./pages/Templates/TemplateDetail"));
const LinksPage = lazy(() => import("./pages/LinksPage"));
const ActivityLogPage = lazy(() => import("./pages/ActivityLog"));

function AppRoutes() {
  const updateAvailable = useAppUpdateAvailable();
  const location = useLocation();
  const viewerOpen = location.pathname === mermaidViewerPath;
  const viewerState = viewerOpen ? location.state as MermaidViewerLocationState | null : null;
  const previousViewer = useRef<MermaidViewerLocationState | null>(null);

  useLayoutEffect(() => {
    const previous = previousViewer.current;
    previousViewer.current = viewerState;
    if (previous && !viewerOpen && location.key === previous.source.key) {
      window.scrollTo(previous.scrollX, previous.scrollY);
      document.getElementById(previous.openerId)?.focus({ preventScroll: true });
    }
  }, [location.key, viewerOpen, viewerState]);

  return (
    <>
      {/* 図を開いている間も元の画面を維持し、編集中の内容を保持する。 */}
      {(!viewerOpen || viewerState) && <div hidden={viewerOpen}>
        <Routes location={viewerState?.source ?? location}>
          <Route path="/" element={<NuqsAdapter><Layout updateAvailable={updateAvailable} /></NuqsAdapter>}>
            <Route index element={<Navigate to="/memos" replace />} />
            <Route path="memos" element={<MemosList />} />
            <Route path="memos/new" element={<MemoNew />} />
            <Route path="memos/:id" element={<MemoDetail />} />
            <Route path="memos/:id/edit" element={<MemoEdit />} />
            <Route path="tasks" element={<TasksList />} />
            <Route path="tasks/new" element={<TaskNew />} />
            <Route path="tasks/:id" element={<TaskDetail />} />
            <Route path="tasks/:id/edit" element={<TaskEdit />} />
            <Route path="projects" element={<ProjectsList />} />
            <Route path="projects/new" element={<ProjectNew />} />
            <Route path="projects/:id" element={<ProjectDetail />}>
              <Route index element={<ProjectDefaultRedirect />} />
              <Route path="kanban" element={<KanbanView />} />
              <Route path="list" element={<ListView />} />
            </Route>
            <Route path="calendar" element={<Calendar />} />
            <Route path="articles" element={<ArticleList />} />
            <Route path="articles/new" element={<ArticleNew />} />
            <Route path="articles/:id" element={<ArticleReader />} />
            <Route path="links" element={<LinksPage />} />
            <Route path="templates" element={<TemplatesList />} />
            <Route path="templates/new" element={<TemplateNew />} />
            <Route path="templates/:id" element={<TemplateDetail />} />
            <Route path="activity" element={<ActivityLogPage />} />
          </Route>
        </Routes>
      </div>}
      {viewerOpen && (
        <Suspense fallback={<LoadingState message="Loading diagram…" />}>
          <MermaidDiagramPage updateAvailable={updateAvailable} />
        </Suspense>
      )}
    </>
  );
}

function App() {
  return (
    <ErrorBoundary>
      <BrowserRouter>
        <AppRoutes />
      </BrowserRouter>
    </ErrorBoundary>
  );
}

export default App;
