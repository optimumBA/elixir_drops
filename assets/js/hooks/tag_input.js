let TagInputHooks = {}

// Turns what is typed into the tags field into tags on Enter or a comma,
// without submitting the surrounding form.
TagInputHooks.TagInput = {
  mounted() {
    this.commit = (text) => {
      if (text.trim()) this.pushEventTo(this.el, 'add_tags', { tags: text })
    }

    this.onKeydown = (event) => {
      if (event.key !== 'Enter' || event.isComposing) return
      event.preventDefault()
      const text = this.el.value
      this.el.value = ''
      this.commit(text)
    }

    this.onInput = () => {
      const parts = this.el.value.split(',')
      if (parts.length === 1) return
      this.el.value = parts.pop().trimStart()
      this.commit(parts.join(','))
    }

    this.el.addEventListener('keydown', this.onKeydown)
    this.el.addEventListener('input', this.onInput)

    // The text was taken along with a save.
    this.handleEvent('tag_input_committed', () => {
      this.el.value = ''
    })
  },

  destroyed() {
    this.el.removeEventListener('keydown', this.onKeydown)
    this.el.removeEventListener('input', this.onInput)
  },
}

export default TagInputHooks
