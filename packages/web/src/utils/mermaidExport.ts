export function diagramSize(svg: SVGSVGElement) {
  const viewBox = svg.getAttribute('viewBox')?.trim().split(/[\s,]+/).map(Number);
  const width = viewBox?.[2] ?? parseFloat(svg.getAttribute('width') ?? '');
  const height = viewBox?.[3] ?? parseFloat(svg.getAttribute('height') ?? '');
  if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0) {
    throw new Error('Invalid diagram dimensions');
  }
  return { width, height };
}

function saveBlob(blob: Blob, extension: 'svg' | 'png') {
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = `mermaid-diagram.${extension}`;
  document.body.append(link);
  link.click();
  link.remove();
  window.setTimeout(() => URL.revokeObjectURL(url), 1000);
}

export async function saveMermaidDiagram(svg: SVGSVGElement, format: 'svg' | 'png') {
  const { width, height } = diagramSize(svg);
  const copy = svg.cloneNode(true) as SVGSVGElement;
  copy.style.removeProperty('max-width');
  copy.setAttribute('width', String(width));
  copy.setAttribute('height', String(height));
  const markup = new XMLSerializer().serializeToString(copy);
  if (format === 'svg') {
    saveBlob(new Blob([markup], { type: 'image/svg+xml' }), format);
    return;
  }

  // foreignObject のある SVG も Canvas から読み出せるよう data URL で読み込む。
  const image = new Image();
  image.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(markup)}`;
  await image.decode();

  const canvas = document.createElement('canvas');
  canvas.width = Math.ceil(width * 2);
  canvas.height = Math.ceil(height * 2);
  const context = canvas.getContext('2d');
  if (!context) throw new Error('Unable to create image');
  context.fillStyle = '#fff';
  context.fillRect(0, 0, canvas.width, canvas.height);
  context.drawImage(image, 0, 0, canvas.width, canvas.height);

  const blob = await new Promise<Blob>((resolve, reject) => {
    canvas.toBlob((result) => {
      if (result) resolve(result);
      else reject(new Error('Unable to encode image'));
    }, 'image/png');
  });
  saveBlob(blob, format);
}
