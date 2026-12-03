import { useNavigate } from 'react-router-dom';
import { useCommentDraft } from '../hooks/useCommentDraft';
import { commentDraftBody } from '../utils/commentOrigin';
import MemoForm from '../components/MemoForm';
import FormPageLayout from '../components/FormPageLayout';

export default function MemoNew() {
  const draft = useCommentDraft();
  const navigate = useNavigate();

  return (
    <FormPageLayout wide backTo={draft?.returnPath ?? "/memos"} backLabel={draft ? "Back to comment" : "Back to memos"} title="Create New Memo">
      <MemoForm
        key={draft?.origin.commentId}
        mode="create"
        initialBodyMd={draft ? commentDraftBody('memo', draft.bodyMd) : undefined}
        commentOrigin={draft?.origin}
        onCancel={draft ? () => navigate(draft.returnPath, { replace: true }) : undefined}
      />
    </FormPageLayout>
  );
}
