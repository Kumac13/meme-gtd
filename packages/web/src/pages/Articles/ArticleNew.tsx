import { useNavigate } from 'react-router-dom';
import { useCommentDraft } from '../../hooks/useCommentDraft';
import ArticleForm from '../../components/ArticleForm';
import FormPageLayout from '../../components/FormPageLayout';
import TemplateCreationFlow from '../../components/TemplateCreationFlow';

/**
 * New Article page. Same flow as New Task: a pre-screen chooses Blank or an
 * article-target template (the template's body/labels/projects prefill the
 * form; the title stays empty).
 */
export default function ArticleNew() {
  const draft = useCommentDraft();
  const navigate = useNavigate();

  return (
    <FormPageLayout wide backTo={draft?.returnPath ?? "/articles"} backLabel={draft ? "Back to comment" : "Back to articles"} title="Create New Article">
      {draft ? (
        <ArticleForm
          key={draft.origin.commentId}
          initialBodyMd={draft.bodyMd}
          commentOrigin={draft.origin}
          onCancel={() => navigate(draft.returnPath, { replace: true })}
        />
      ) : (
        <TemplateCreationFlow target="article">
          {(initialValues) => (
            <ArticleForm
              initialBodyMd={initialValues.bodyMd}
              initialLabelIds={initialValues.labelIds}
              initialProjectIds={initialValues.projectIds}
            />
          )}
        </TemplateCreationFlow>
      )}
    </FormPageLayout>
  );
}
